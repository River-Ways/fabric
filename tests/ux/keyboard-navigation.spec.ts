import { test, expect } from '@playwright/test'

/**
 * Keyboard navigation tests. These ensure core user flows can be completed
 * without a mouse.
 *
 * The login form is fully keyboard-operable on the public surface, so it always
 * runs. Session-dependent legs (/app/*) are opt-in via PRODUCTION_E2E=1 +
 * E2E_EMAIL/E2E_PASSWORD. This file previously seeded an `avenize_demo`
 * localStorage shim that the product has removed.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('Keyboard Navigation (public)', () => {
  test('[Keyboard] Login form can be submitted with keyboard only', async ({ page }) => {
    let signInRequestSeen = false

    await page.route('**/rest/v1/rpc/check_auth_rate_limit**', async (route) => {
      await route.fulfill({
        status: 200,
        contentType: 'application/json',
        body: JSON.stringify([{ allowed: true, attempts: 0, retry_after: 0 }]),
      })
    })

    await page.route('**/auth/v1/token**', async (route) => {
      signInRequestSeen = true
      await route.fulfill({
        status: 400,
        contentType: 'application/json',
        body: JSON.stringify({
          error: 'invalid_credentials',
          error_description: 'Invalid login credentials',
          msg: 'Invalid login credentials',
        }),
      })
    })

    await page.goto('/login')

    const emailInput = page.locator('input[type="email"]').first()
    const passwordInput = page.locator('input[type="password"]').first()
    await expect(emailInput).toBeVisible()
    await expect(passwordInput).toBeVisible()

    await emailInput.focus()
    await page.keyboard.type('test@example.com')
    await page.keyboard.press('Tab')
    await page.keyboard.type('password123')

    // Prefer Enter on the password field. WebKit can skip implicit form
    // submission for a controlled password input, and a single blind Tab can
    // land on the password-visibility toggle instead of the submit control, so
    // advance focus (keyboard only) until the submit button has it.
    await passwordInput.press('Enter')
    await page.waitForTimeout(500)

    for (let i = 0; i < 8 && !signInRequestSeen; i++) {
      const onSubmit = await page.evaluate(() => document.activeElement?.matches('button[type="submit"]') ?? false)
      if (onSubmit) {
        await page.keyboard.press('Enter')
        break
      }
      await page.keyboard.press('Tab')
    }

    // The submit handler ran iff the app surfaces its outcome to the user. With
    // no reachable backend that is a credential/connection alert; with the
    // mocked route it is the mocked invalid-credentials alert. Asserting on the
    // user-visible alert rather than the intercepted request keeps this test
    // browser-agnostic (WebKit does not reliably surface cross-origin
    // placeholder-host routes to Playwright).
    await expect(page.locator('[role="alert"]').first()).toBeVisible({ timeout: 10000 })
    await expect(page).toHaveURL(/\/login/)
  })

  test('[Keyboard] Focus indicator is visible on interactive elements', async ({ page }) => {
    await page.goto('/login')
    await page.locator('body').click()
    await page.keyboard.press('Tab')

    const focusedElement = page.locator(':focus')
    await expect(focusedElement).toBeVisible()
  })
})

test.describe('Keyboard Navigation (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  test('[Keyboard] Skip link moves focus directly to the main workspace', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    await page.keyboard.press('Tab')
    const skipLink = page.getByRole('link', { name: /skip to main content/i })
    await expect(skipLink).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(page.locator('#avenize-main-content')).toBeFocused()
  })

  test('[Keyboard] Dashboard navigation works with Tab key', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    // Tabbing must move focus to a visible element within a sane number of
    // steps — the app must not trap or lose focus.
    let reachedVisibleFocus = false
    for (let i = 0; i < 20; i++) {
      await page.keyboard.press('Tab')
      const focused = page.locator(':focus')
      if (await focused.isVisible().catch(() => false)) {
        reachedVisibleFocus = true
        break
      }
    }
    expect(reachedVisibleFocus).toBe(true)
  })
})
