import { test, expect } from '@playwright/test'

/**
 * Navigation tests - ensure all nav items work correctly.
 *
 * Two classes of check:
 *  - Public routing (legacy path redirects) works without a session and always
 *    runs.
 *  - Authenticated navigation (/app/*, sidebar) needs a real member session, so
 *    it is opt-in via PRODUCTION_E2E=1 + E2E_EMAIL/E2E_PASSWORD, matching
 *    production-auth-funnel.spec.ts. The old `avenize_demo` localStorage shim
 *    this file used to seed was removed from the product, so it could no longer
 *    reach an authenticated surface.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('Navigation (public routing)', () => {
  test('[Navigation] Old flat paths redirect to /app/...', async ({ page }) => {
    const oldPaths = ['/chat', '/crm', '/tasks', '/settings']

    for (const oldPath of oldPaths) {
      await page.goto(oldPath)
      await page.waitForLoadState('networkidle')

      // Should redirect into the /app namespace. Without a session the app
      // sends the user to /login?redirect=/app/... — decode so both the direct
      // redirect and the login-preserving redirect satisfy the contract.
      const currentUrl = decodeURIComponent(page.url())
      expect(currentUrl, `${oldPath} should redirect into /app/...`).toContain('/app/')

      const notFound = await page.getByText(/page not found|404/i).isVisible().catch(() => false)
      expect(notFound, `${oldPath} redirect should not show 404`).toBe(false)
    }
  })
})

test.describe('Navigation (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  test('[Navigation] Every sidebar nav item navigates to a real page, not 404', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    const navLinks = page.locator('aside nav a, nav a')
    const linkCount = await navLinks.count()

    expect(linkCount, 'Should have navigation links').toBeGreaterThan(0)

    for (let i = 0; i < linkCount; i++) {
      const link = navLinks.nth(i)
      const isVisible = await link.isVisible().catch(() => false)
      if (!isVisible) continue

      const href = await link.getAttribute('href')
      const text = await link.textContent()
      if (!href || href.startsWith('http') || href === '#') continue

      await link.click()
      await page.waitForLoadState('networkidle')
      await page.waitForTimeout(300)

      const notFoundVisible = await page.getByText(/page not found|404/i).isVisible().catch(() => false)
      expect(notFoundVisible,
        `Navigation to "${href}" (${text?.trim()}) resulted in 404. Current URL: ${page.url()}`
      ).toBe(false)

      await page.goto('/app')
      await page.waitForLoadState('networkidle')
    }
  })

  test('[Navigation] Collapsed groups retain a valid controlled panel', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    const reachDisclosure = page.locator('aside button[aria-controls="nav-group-reach-items"]')
    await expect(reachDisclosure).toHaveAttribute('aria-expanded', 'false')
    const panel = page.locator('#nav-group-reach-items')
    await expect(panel).toHaveCount(1)
    await expect(panel).toBeHidden()

    await reachDisclosure.click()
    await expect(reachDisclosure).toHaveAttribute('aria-expanded', 'true')
    await expect(panel).toBeVisible()
  })

  test('[Navigation] Large groups progressively disclose the remaining destinations', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    const reachDisclosure = page.locator('aside button[aria-controls="nav-group-reach-items"]')
    await reachDisclosure.click()
    const panel = page.locator('#nav-group-reach-items')
    const showAll = panel.getByRole('button', { name: /^show all \d+/i })
    await expect(showAll).toBeVisible()
    await showAll.click()
    await expect(panel.getByRole('button', { name: /^show less$/i })).toBeVisible()
    expect(await panel.locator('a').count()).toBeGreaterThan(6)

    await panel.getByRole('button', { name: /^show less$/i }).click()
    expect(await panel.locator('a').count()).toBe(6)
  })

  test('[Navigation] Active section expands and exposes its disclosure state', async ({ page }) => {
    await page.goto('/app/crm')
    await page.waitForLoadState('networkidle')

    const reachDisclosure = page.locator('aside button[aria-controls="nav-group-reach"]')
    await expect(reachDisclosure).toBeVisible()
    await expect(reachDisclosure).toHaveAttribute('aria-expanded', 'true')
    await expect(page.locator('#nav-group-reach-items a[href="/app/crm"]')).toBeVisible()
  })

  test('[Design] CRM uses the shared responsive page header', async ({ page }) => {
    await page.goto('/app/crm')
    await page.waitForLoadState('networkidle')

    const header = page.locator('[data-avenize-pattern="page-header"]')
    await expect(header).toBeVisible()
    await expect(header.getByRole('heading', { level: 1, name: 'CRM' })).toBeVisible()
    await expect(header.locator('.av-page-description')).toBeVisible()

    await page.setViewportSize({ width: 390, height: 844 })
    await expect(header).toBeVisible()
    const bounds = await header.boundingBox()
    expect(bounds?.width).toBeLessThanOrEqual(390)
  })

  test('[Design] Finance uses the shared segmented view control', async ({ page }) => {
    await page.goto('/app/finance')
    await page.waitForLoadState('networkidle')

    const views = page.getByRole('group', { name: 'Finance sections' })
    await expect(views).toBeVisible()
    const banking = views.getByRole('button', { name: /banking/i })
    await banking.click()
    await expect(banking).toHaveAttribute('aria-pressed', 'true')

    await page.setViewportSize({ width: 390, height: 844 })
    const bounds = await views.boundingBox()
    expect(bounds?.width).toBeLessThanOrEqual(390)
    expect(await banking.evaluate((element) => getComputedStyle(element).minHeight)).toBe('44px')
  })

  test('[Navigation] Dashboard loads correctly', async ({ page }) => {
    await page.goto('/app')
    await page.waitForLoadState('networkidle')

    const bodyText = await page.locator('body').textContent()
    expect(bodyText?.length).toBeGreaterThan(100)

    const notFound = await page.getByText(/page not found/i).isVisible().catch(() => false)
    expect(notFound).toBe(false)
  })

  test('[Navigation] Direct URL access works for all routes', async ({ page }) => {
    const routes = ['/app', '/app/chat', '/app/crm', '/app/tasks', '/app/calendar', '/app/settings']

    for (const route of routes) {
      await page.goto(route)
      await page.waitForLoadState('networkidle')

      const notFound = await page.getByText(/page not found|404/i).isVisible().catch(() => false)
      expect(notFound, `Route ${route} should not show 404`).toBe(false)
    }
  })
})
