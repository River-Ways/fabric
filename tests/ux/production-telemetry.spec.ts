import { test, expect } from '@playwright/test'

const productionEnabled = process.env.PRODUCTION_E2E === '1'

test.describe('Production acquisition telemetry gate', () => {
  test.skip(!productionEnabled, 'Production telemetry gate is opt-in; set PRODUCTION_E2E=1 to run against a live environment.')

  test('honors consent before loading marketing telemetry and activates configured tags after consent', async ({ page }) => {
    await page.addInitScript(() => localStorage.clear())

    await page.goto('/signup?utm_source=google&utm_medium=cpc&utm_campaign=telemetry-gate&gclid=telemetry-gclid&fbclid=telemetry-fbclid&ttclid=telemetry-ttclid&msclkid=telemetry-msclkid')
    // Attribution is captured on signup mount; the guided entry then leads to
    // the credential form on the workspace path.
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

    const beforeConsent = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
    expect(beforeConsent.some((url) => url.includes('googletagmanager.com/gtm.js'))).toBe(false)
    expect(beforeConsent.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)

    const accept = page.getByRole('button', { name: /^accept all$/i })
    await expect(accept).toBeVisible()
    await accept.click()

    await expect.poll(async () => page.evaluate(() => Boolean((window as any).__avenizeGtmLoaded))).toBe(true)

    await expect.poll(async () => {
      const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
      return resources.some((url) => url.includes('googletagmanager.com/gtm.js'))
    }).toBe(true)

    const consent = await page.evaluate(() => JSON.parse(localStorage.getItem('cookie_consent') || '{}'))
    expect(consent.analytics).toBe(true)
    expect(consent.marketing).toBe(true)

    await expect.poll(async () => {
      const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
      return resources.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))
    }).toBe(true)

    const gtmAndClarity = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name).filter((url) => /googletagmanager\.com|clarity\.ms/i.test(url)))
    expect(gtmAndClarity.some((url) => /googletagmanager\.com\/gtm\.js/i.test(url))).toBe(true)
  })
  test('does not load Meta Pixel for analytics-only consent', async ({ page }) => {
    await page.addInitScript(() => {
      localStorage.setItem('cookie_consent', JSON.stringify({
        essential: true,
        analytics: true,
        marketing: false,
        functional: false,
      }))
    })

    await page.goto('/signup?utm_source=consent-boundary-test')
    await expect.poll(async () => page.evaluate(() => Boolean((window as any).__avenizeGtmLoaded))).toBe(true)
    await expect.poll(async () => {
      const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
      return resources.some((url) => url.includes('googletagmanager.com/gtm.js'))
    }).toBe(true)

    const consent = await page.evaluate(() => JSON.parse(localStorage.getItem('cookie_consent') || '{}'))
    expect(consent.analytics).toBe(true)
    expect(consent.marketing).toBe(false)

    const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
    expect(resources.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))).toBe(false)

    const consentUpdates = await page.evaluate(() => {
      const layer = (window as any).dataLayer || []
      return layer
        .filter((entry: any) => entry?.[0] === 'consent' && entry?.[1] === 'update')
        .map((entry: any) => entry?.[2])
    })
    expect(consentUpdates.at(-1)?.ad_storage).toBe('denied')
    expect(consentUpdates.at(-1)?.ad_user_data).toBe('denied')
    expect(consentUpdates.at(-1)?.ad_personalization).toBe('denied')
  })

})
