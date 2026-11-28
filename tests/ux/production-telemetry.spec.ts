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

    await expect.poll(async () => page.evaluate(() => Boolean((window as any).__avenizeGoogleTagLoaded))).toBe(true)

    await expect.poll(async () => {
      const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
      return resources.some((url) => url.includes('googletagmanager.com/gtm.js?id=G-Y3Z19CEEP8'))
    }).toBe(true)

    const consent = await page.evaluate(() => JSON.parse(localStorage.getItem('cookie_consent') || '{}'))
    expect(consent.analytics).toBe(true)
    expect(consent.marketing).toBe(true)

    await expect.poll(async () => {
      const resources = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name))
      return resources.some((url) => url.includes('connect.facebook.net') && url.includes('fbevents.js'))
    }).toBe(true)

    const gtmAndClarity = await page.evaluate(() => performance.getEntriesByType('resource').map((entry) => (entry as PerformanceResourceTiming).name).filter((url) => /\/metrics\/\?id=G-Y3Z19CEEP8|clarity\.ms/i.test(url)))
    expect(gtmAndClarity.some((url) => /\/metrics\/\?id=G-Y3Z19CEEP8/i.test(url))).toBe(true)
  })
})
