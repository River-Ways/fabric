import { test, expect } from '@playwright/test'

const productionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('Production auth + funnel gate', () => {
  test.skip(!productionEnabled, 'Production gate is opt-in; set PRODUCTION_E2E=1 to run against a live environment.')

  test('requires a dedicated production E2E account', async () => {
    expect(email, 'E2E_EMAIL must be provided for the real production auth gate.').toBeTruthy()
    expect(password, 'E2E_PASSWORD must be provided for the real production auth gate.').toBeTruthy()
  })

  test('preserves paid-click attribution on the real signup surface', async ({ page }) => {
    await page.goto('/signup?utm_source=google&utm_medium=cpc&utm_campaign=production-auth-gate&gclid=gate-gclid&fbclid=gate-fbclid&ttclid=gate-ttclid&msclkid=gate-msclkid')
    // Attribution is captured on signup mount; the guided entry then leads to
    // the credential form on the workspace path.
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await expect(page.locator('input[type="email"]').first()).toBeVisible()

    const stored = await page.evaluate(() => {
      const raw = window.localStorage.getItem('avenize_attribution')
      return raw ? JSON.parse(raw) : null
    })

    expect(stored?.firstTouch?.source).toBe('google')
    expect(stored?.firstTouch?.medium).toBe('cpc')
    expect(stored?.firstTouch?.gclid).toBe('gate-gclid')
    expect(stored?.firstTouch?.fbclid).toBe('gate-fbclid')
    expect(stored?.firstTouch?.ttclid).toBe('gate-ttclid')
    expect(stored?.firstTouch?.msclkid).toBe('gate-msclkid')
    expect(stored?.lastTouch?.campaign).toBe('production-auth-gate')
  })

  test('signs in through the real production UI and reaches a member workspace', async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')

    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()

    await page.waitForURL(/\/app(?:\/|$)|\/onboarding(?:\/|$)/, { timeout: 30000 })
    const url = new URL(page.url())

    expect(url.pathname, 'The dedicated production E2E account must already have a business membership; an onboarding redirect is not a green production auth result.').toMatch(/^\/app(?:\/|$)/)

    await page.goto('/app')
    await expect(page).not.toHaveURL(/\/login(?:\/|$)/)
    await expect(page.locator('body')).not.toContainText(/something went wrong|failed to load/i)
  })

  test('authenticated user can enter the pricing checkout surface', async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')

    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })

    await page.goto('/upgrade?plan=starter&billing=monthly')
    await expect(page.locator('body')).not.toContainText('404')
    await expect(page.getByText(/complete your payment/i)).toBeVisible()
    await expect(page.locator('body')).not.toContainText(/free trial/i)
  })
})
