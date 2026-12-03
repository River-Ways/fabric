import { test, expect } from '@playwright/test'

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('Theme mode (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test('Light and dark selections update the root mode and app surface tokens', async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')

    // The test verifies the live UI without persisting a branding preference.
    await page.route('**/rest/v1/business_branding**', async (route) => {
      if (['POST', 'PATCH', 'PUT', 'DELETE'].includes(route.request().method())) {
        await route.fulfill({ status: 204, body: '' })
        return
      }
      await route.continue()
    })

    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })

    await page.goto('/app/branding')
    await page.waitForLoadState('networkidle')
    await page.getByRole('button', { name: /theme/i }).click()

    await page.getByRole('button', { name: /^dark$/i }).click()
    await expect(page.locator('html')).toHaveClass(/\bdark\b/)
    const darkSurface = await page.locator('[data-avenize-surface="app"].av-app-shell').evaluate(
      (element) => getComputedStyle(element).backgroundColor,
    )
    expect(darkSurface).not.toBe('rgb(244, 246, 241)')
    expect(darkSurface).not.toBe('rgb(255, 255, 255)')

    await page.getByRole('button', { name: /^light$/i }).click()
    await expect(page.locator('html')).not.toHaveClass(/\bdark\b/)
  })
})
