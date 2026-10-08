import { test, expect } from '@playwright/test'

/**
 * Empty state and first-run experience tests.
 *
 * Public surfaces (login / signup / onboarding) always run. Authenticated
 * surfaces (/app/*) need a real member session, so they are opt-in via
 * PRODUCTION_E2E=1 + E2E_EMAIL/E2E_PASSWORD, matching
 * production-auth-funnel.spec.ts. This file used to seed an `avenize_demo`
 * localStorage shim that the product has since removed, so it could no longer
 * reach an authenticated surface.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('First Run Experience (public)', () => {
  test('[First Run] Onboarding flow is accessible', async ({ page }) => {
    await page.goto('/onboarding')
    await page.waitForLoadState('networkidle')

    // Onboarding is session-gated: a signed-out visitor is sent to login with a
    // preserved return path. Either the onboarding UI or that safe redirect is
    // acceptable — a blank screen or 404 is not.
    const url = decodeURIComponent(page.url())
    const onOnboarding = url.includes('/onboarding')
    const redirectedToLogin = url.includes('/login')

    if (onOnboarding) {
      const hasNextButton =
        await page.locator('button:has-text("Next"), button:has-text("Continue"), button:has-text("Get Started")').count() > 0
      expect(hasNextButton).toBe(true)
    } else {
      expect(redirectedToLogin, 'Signed-out onboarding access must redirect to login').toBe(true)
    }

    const notFound = await page.getByText(/page not found|404/i).isVisible().catch(() => false)
    expect(notFound).toBe(false)
  })

  test('[First Run] Login page shows signup link', async ({ page }) => {
    await page.goto('/login')
    await page.waitForLoadState('networkidle')

    // The canonical signup entry lives on the login surface (labelled
    // "Set up your business").
    const hasSignupLink =
      await page.locator('a:has-text("Sign up"), a:has-text("Register"), a:has-text("Create account"), a:has-text("Set up your business")').count() > 0 ||
      await page.locator('text=/don.*t have.*account/i').count() > 0

    expect(hasSignupLink).toBe(true)
  })

  test('[First Run] Signup page shows login link', async ({ page }) => {
    await page.goto('/signup')
    await page.waitForLoadState('networkidle')

    const hasLoginLink =
      await page.locator('a:has-text("Log in"), a:has-text("Sign in"), a:has-text("Login")').count() > 0 ||
      await page.locator('text=/already.*account/i').count() > 0

    expect(hasLoginLink).toBe(true)
  })
})

test.describe('Empty states (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  test('[Empty State] Dashboard shows guidance for new users', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const bodyText = await page.locator('body').textContent()
    expect(bodyText?.trim().length).toBeGreaterThan(100)

    const hasContent =
      await page.locator('button:has-text("Add"), button:has-text("Create"), button:has-text("New")').count() > 0 ||
      await page.locator('text=/get started|welcome|add your|first/i').count() > 0 ||
      await page.locator('a:has-text("Add"), a:has-text("Create")').count() > 0

    expect(hasContent).toBe(true)
  })

  test('[Empty State] CRM shows guidance when no contacts', async ({ page }) => {
    await page.goto('/app/crm')
    await page.waitForLoadState('networkidle')

    const hasAddCTA =
      await page.locator('button:has-text("Add"), button:has-text("Create")').count() > 0 ||
      await page.locator('text=/add.*contact|no.*contact|get started/i').count() > 0

    expect(hasAddCTA).toBe(true)
  })

  test('[Empty State] Pages load without blank screens', async ({ page }) => {
    const pages = ['/app/dashboard', '/app/crm', '/app/tasks']

    for (const path of pages) {
      await page.goto(path)
      await page.waitForLoadState('domcontentloaded')
      await page.waitForTimeout(1000)

      const visibleContent = await page.locator('main, [role="main"], .main, body').first().isVisible()
      expect(visibleContent).toBe(true)

      const bodyText = await page.locator('body').textContent()
      expect(bodyText?.trim().length).toBeGreaterThan(0)
    }
  })

  test('[Navigation] Sidebar shows main sections', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    // The sidebar must offer navigation to at least one of the core sections.
    const hasNav = await page.locator('aside nav a, nav a').count() > 0
    expect(hasNav).toBe(true)
  })

  test('[Navigation] User can always find settings', async ({ page }) => {
    await page.goto('/app/dashboard')
    await page.waitForLoadState('networkidle')

    const hasSettings =
      await page.locator('text=/settings|profile|preferences/i').count() > 0 ||
      await page.locator('[aria-label*="settings"], [aria-label*="profile"]').count() > 0

    expect(hasSettings).toBe(true)
  })
})
