import { expect, test } from '@playwright/test'

const consentKey = 'avenize_marketing_consent_v1'
const googleTagPattern = 'https://www.googletagmanager.com/gtag/js*'

async function consentEvents(page: import('@playwright/test').Page) {
  return page.evaluate(() => {
    const layer = (window as Window & { dataLayer?: IArguments[] }).dataLayer || []
    return layer.map((entry) => Array.from(entry))
  })
}

test.describe('marketing consent', () => {
  test.beforeEach(async ({ page }) => {
    await page.addInitScript((key) => window.localStorage.removeItem(key), consentKey)
    await page.route(googleTagPattern, (route) => route.fulfill({
      status: 200,
      contentType: 'application/javascript',
      body: '/* Google tag network stub for consent tests */',
    }))
    await page.goto('/marketing/index.html')
  })

  test('denies optional storage and does not load GA4 before a choice', async ({ page }) => {
    await expect(page.getByRole('dialog', { name: /Choose how Avenize uses optional cookies/i })).toBeVisible()
    await expect(page.locator('script[data-avenize-marketing-gtag]')).toHaveCount(0)

    const events = await consentEvents(page)
    const defaults = events.find((entry) => entry[0] === 'consent' && entry[1] === 'default')
    expect(defaults?.[2]).toMatchObject({
      analytics_storage: 'denied',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
    })
  })

  test('rejects optional storage and remembers the choice', async ({ page }) => {
    await page.getByRole('button', { name: /Reject optional/i }).click()

    await expect(page.locator('#avenize-consent-banner')).toBeHidden()
    await expect(page.locator('script[data-avenize-marketing-gtag]')).toHaveCount(0)
    await expect.poll(() => page.evaluate((key) => JSON.parse(localStorage.getItem(key) || 'null'), consentKey))
      .toMatchObject({ version: 1, analytics: false, advertising: false })

    await page.reload()
    await expect(page.locator('#avenize-consent-banner')).toBeHidden()
    await expect(page.locator('#avenize-consent-floating')).toBeVisible()
    await expect(page.locator('script[data-avenize-marketing-gtag]')).toHaveCount(0)
  })

  test('loads the marketing GA4 tag only after analytics consent', async ({ page }) => {
    await page.getByRole('button', { name: /Accept all/i }).click()

    await expect(page.locator('script[data-avenize-marketing-gtag]')).toHaveCount(1)
    const events = await consentEvents(page)
    const update = events.find((entry) => entry[0] === 'consent' && entry[1] === 'update')
    expect(update?.[2]).toMatchObject({
      analytics_storage: 'granted',
      ad_storage: 'granted',
      ad_user_data: 'granted',
      ad_personalization: 'granted',
    })
    await expect.poll(() => page.evaluate((key) => JSON.parse(localStorage.getItem(key) || 'null'), consentKey))
      .toMatchObject({ version: 1, analytics: true, advertising: true })

    await page.evaluate(() => {
      const link = document.querySelector('.home-hero a[href="/signup"]')
      link?.addEventListener('click', (event) => event.preventDefault(), { once: true })
      ;(link as HTMLAnchorElement | null)?.click()
    })
    const afterCtaClick = await consentEvents(page)
    const cta = afterCtaClick.find((entry) => entry[0] === 'event' && entry[1] === 'cta_click')
    expect(cta?.[2]).toMatchObject({
      cta_type: 'signup',
      cta_location: 'hero',
      destination: '/signup',
    })
  })

  test('allows analytics without granting advertising storage', async ({ page }) => {
    await page.getByRole('button', { name: /Manage choices/i }).click()
    await expect(page.locator('#avenize-consent-preferences')).toBeVisible()
    await page.locator('#avenize-consent-analytics').check()
    await page.getByRole('button', { name: /Save my choices/i }).click()

    await expect(page.locator('script[data-avenize-marketing-gtag]')).toHaveCount(1)
    const events = await consentEvents(page)
    const update = events.find((entry) => entry[0] === 'consent' && entry[1] === 'update')
    expect(update?.[2]).toMatchObject({
      analytics_storage: 'granted',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
    })
  })
})
