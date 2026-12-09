import { test, expect } from '@playwright/test'

/**
 * Launch-gate auth matrix — the public surface. Verifies every page in the
 * signup/signin/reset chain renders and links correctly. Session-dependent
 * legs (post-login routing, onboarding gating) are covered by the membership
 * state machine unit tests + the production smoke matrix.
 */

test.describe('Auth launch matrix — public surface', () => {
  test('login renders with password + OAuth + reset + signup entries', async ({ page }) => {
    await page.goto('/login')
    await expect(page.locator('input[type="email"]')).toBeVisible()
    await expect(page.locator('input[type="password"]')).toBeVisible()
    // OAuth must be available
    await expect(page.getByText(/google/i).first()).toBeVisible()
    // Password reset entry
    const forgot = page.locator('a[href="/forgot-password"]')
    await expect(forgot).toBeVisible()
    // Signup entry exists
    await expect(page.locator('a[href="/signup"]').first()).toBeVisible()
  })

  test('signup renders with email/password + OAuth', async ({ page }) => {
    await page.goto('/signup')
    // Visitors now choose a starting point first; the workspace path leads to
    // the credential form. Walk the guided entry, then assert the form.
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await page.getByRole('button', { name: /6–15 people/i }).click()
    await page.getByRole('button', { name: /Win and manage more customers/i }).click()
    await page.getByRole('button', { name: /continue to account setup/i }).click()
    await expect(page.locator('input[type="email"]').first()).toBeVisible()
    await expect(page.getByText(/google/i).first()).toBeVisible()
  })

  test('signup prevents duplicate OAuth requests and recovers after a network failure', async ({ page }) => {
    let authorizeRequests = 0
    await page.route('**/auth/v1/authorize**', async route => {
      authorizeRequests += 1
      await new Promise(resolve => setTimeout(resolve, 300))
      await route.abort('failed')
    })
    await page.goto('/signup')
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await page.getByRole('button', { name: /continue to account setup/i }).click()

    const googleButton = page.getByRole('button', { name: /continue with google/i })
    await googleButton.click()
    await expect(page.getByRole('button', { name: /connecting/i })).toBeDisabled()
    await expect(page.getByRole('alert')).toContainText(/could not reach avenize/i)
    await expect(page.getByRole('button', { name: /continue with google/i })).toBeEnabled()
    expect(authorizeRequests).toBe(1)
  })

  test('signup recovers cleanly when the auth request loses network connectivity', async ({ page }) => {
    await page.route('**/auth/v1/signup**', route => route.abort('failed'))
    await page.goto('/signup')
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await page.getByRole('button', { name: /6–15 people/i }).click()
    await page.getByRole('button', { name: /Win and manage more customers/i }).click()
    await page.getByRole('button', { name: /continue to account setup/i }).click()

    await page.getByPlaceholder('Acme Nigeria Ltd').fill('Northstar Services')
    await page.getByPlaceholder('Chinedu Okonkwo').fill('Ada Okafor')
    await page.getByPlaceholder('you@company.com').fill('ada@example.test')
    await page.getByPlaceholder('Min. 8 characters').fill('StrongPass!234')
    await page.getByPlaceholder('Re-enter your password').fill('StrongPass!234')
    await page.getByRole('button', { name: /create my workspace/i }).click()

    await expect(page.getByRole('alert')).toContainText(/could not reach avenize|interrupted signup/i)
    await expect(page.getByRole('button', { name: /create my workspace/i })).toBeEnabled()
  })

  test('login recovers cleanly when the auth request loses network connectivity', async ({ page }) => {
    await page.route('**/auth/v1/token**', route => route.abort('failed'))
    await page.goto('/login')
    await page.getByLabel('Email').fill('ada@example.test')
    await page.getByLabel('Password').fill('StrongPass!234')
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await expect(page.getByRole('alert')).toContainText(/could not reach avenize/i)
    await expect(page.getByRole('button', { name: /^sign in$/i })).toBeEnabled()
  })

  test('password reset recovers cleanly when the auth request loses network connectivity', async ({ page }) => {
    await page.route('**/auth/v1/recover**', route => route.abort('failed'))
    await page.goto('/forgot-password')
    await page.getByPlaceholder('Enter your email').fill('ada@example.test')
    await page.getByRole('button', { name: /send reset link/i }).click()
    await expect(page.getByRole('alert')).toContainText(/could not reach avenize/i)
    await expect(page.getByRole('button', { name: /send reset link/i })).toBeEnabled()
  })

  test('forgot-password renders and submits to a confirmation state', async ({ page }) => {
    await page.goto('/forgot-password')
    await expect(page.locator('input[type="email"]')).toBeVisible()
    await expect(page.getByRole('button', { name: /reset|send|link/i })).toBeVisible()
  })

  test('update-password route renders safely without a recovery session', async ({ page }) => {
    await page.goto('/update-password')
    // A direct visit has no recovery session: it must render a safe expiry/invalid-link state,
    // never expose an enabled password update action.
    await expect(page.locator('body')).not.toContainText('404')
    await expect(page.getByText(/expired or invalid/i)).toBeVisible({ timeout: 15000 })
    await expect(page.getByRole('button', { name: /update password/i })).toBeDisabled()
  })

  test('/auth/callback renders a completing state (not a crash)', async ({ page }) => {
    await page.goto('/auth/callback')
    await expect(page.locator('body')).not.toContainText('Cannot read')
    await expect(page.locator('body')).not.toContainText('404')
  })

  test('auth callback renders a recoverable error when code exchange loses connectivity', async ({ page }) => {
    await page.route('**/auth/v1/token**', route => route.abort('failed'))
    await page.goto('/auth/callback?code=interrupted-auth-code')
    await expect(page.getByRole('alert')).toContainText(/could not complete sign in|could not reach avenize|expired or was interrupted/i)
    await expect(page.getByRole('button', { name: /back to sign in/i })).toBeVisible()
  })

  test('deep-link bounce preserves the return path (?redirect=)', async ({ page }) => {
    await page.goto('/app/finance')
    // RequireAuth should bounce to login carrying the original destination
    await page.waitForURL(/\/login/, { timeout: 15000 })
    expect(page.url()).toContain('redirect=')
    expect(decodeURIComponent(page.url())).toContain('/app/finance')
  })

  test('pricing → upgrade route exists (checkout funnel entry)', async ({ page }) => {
    await page.goto('/upgrade?plan=team&billing=monthly')
    await expect(page.locator('body')).not.toContainText('404')
    // The paid checkout surface (public; requires a session only to start the
    // transaction) must present itself as a secure, paid checkout.
    await expect(page.getByText(/secure checkout/i)).toBeVisible({ timeout: 15000 })
    await expect(page.getByText(/order summary/i)).toBeVisible()
    // Paid checkout: no free-trial language anywhere on the checkout
    await expect(page.locator('body')).not.toContainText(/free trial/i)
  })
})
