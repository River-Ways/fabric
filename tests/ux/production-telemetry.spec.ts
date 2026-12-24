import { test, expect } from '@playwright/test'

const productionEnabled = process.env.PRODUCTION_E2E === '1'

async function resources(page: import('@playwright/test').Page): Promise<string[]> {
  return page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
}

test.describe('Production acquisition telemetry gate', () => {
  test.skip(!productionEnabled, 'Production telemetry gate is opt-in; set PRODUCTION_E2E=1 to run against a live environment.')

  test('app funnel loads one Google destination and Meta Pixel only after their respective consent', async ({ page }) => {
    await page.addInitScript(() => localStorage.clear())

    await page.goto('/signup?utm_source=google&utm_medium=cpc&utm_campaign=telemetry-gate&gclid=telemetry-gclid&fbclid=telemetry-fbclid&ttclid=telemetry-ttclid&msclkid=telemetry-msclkid')
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await expect(page.locator('input[type="email"]').first()).toBeVisible()

    const attribution = await page.evaluate(() => {
      const raw = localStorage.getItem('avenize_attribution')
      return raw ? JSON.parse(raw) : null
    })
    expect(attribution?.firstTouch?.gclid).toBe('telemetry-gclid')
    expect(attribution?.firstTouch?.fbclid).toBe('telemetry-fbclid')
    expect(attribution?.firstTouch?.ttclid).toBe('telemetry-ttclid')
    expect(attribution?.firstTouch?.msclkid).toBe('telemetry-msclkid')

    const beforeConsent = await resources(page)
    expect(beforeConsent.some((url) => url.includes('/metrics/'))).toBe(false)
    expect(beforeConsent.some((url) => url.includes('gtm.js') || url.includes('googletagmanager.com'))).toBe(false)
    expect(beforeConsent.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)
    expect(beforeConsent.some((url) => url.includes('static.cloudflareinsights.com'))).toBe(false)

    const accept = page.getByRole('button', { name: /^accept all$/i })
    await expect(accept).toBeVisible()
    await accept.click()

    await expect.poll(async () => page.evaluate(() => Boolean((window as any).__avenizeGoogleTagLoaded))).toBe(true)
    await expect.poll(async () => (await resources(page)).some((url) => url.includes('/metrics/?id=G-Y3Z19CEEP8'))).toBe(true)

    const pixelConfigured = await page.evaluate(() => Boolean((window as any).__avenizeMetaPixelConfigured))
    if (pixelConfigured) {
      await expect.poll(async () => (await resources(page)).some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(true)
    } else {
      expect((await resources(page)).some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)
    }

    const consent = await page.evaluate(() => JSON.parse(localStorage.getItem('cookie_consent') || '{}'))
    expect(consent.analytics).toBe(true)
    expect(consent.marketing).toBe(true)

    const forbidden = (await resources(page)).filter((url) => /googletagmanager\.com|static\.cloudflareinsights\.com|clarity\.ms/i.test(url))
    expect(forbidden).toEqual([])
  })

  test('static marketing pages use the same consent model and first-party Google gateway', async ({ page }) => {
    await page.addInitScript(() => localStorage.clear())
    await page.goto('https://avenize.com/')

    await expect(page.locator('.brand-wordmark')).toHaveText('avenize')
    await expect(page.getByText('THE HOME OF HUMAN PROGRESS')).toBeVisible()
    const accept = page.getByRole('button', { name: /^accept all$/i })
    await expect(accept).toBeVisible()
    const pixelId = await page.locator('meta[name="meta-pixel-id"]').getAttribute('content')
    const beforeConsent = await resources(page)
    expect(beforeConsent.some((url) => url.includes('/metrics/'))).toBe(false)
    expect(beforeConsent.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)

    await accept.click()
    await expect.poll(async () => (await resources(page)).some((url) => url.includes('/metrics/?id=G-Y3Z19CEEP8'))).toBe(true)
    if (pixelId) {
      await expect.poll(async () => (await resources(page)).some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(true)
    } else {
      expect((await resources(page)).some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)
    }

    const forbidden = (await resources(page)).filter((url) => /googletagmanager\.com|static\.cloudflareinsights\.com|clarity\.ms/i.test(url))
    expect(forbidden).toEqual([])
  })
})
