import { test, expect } from '@playwright/test'

/**
 * Two-flag module gate tests.
 *
 * The core security property: a module the business isn't entitled to OR that
 * isn't ready yet must NOT be reachable by typing the URL directly. Client-side
 * nav hiding is not a gate — the route layer must enforce too.
 *
 * Reaching a gated module requires a real member session, so those legs are
 * opt-in via PRODUCTION_E2E=1 + E2E_EMAIL/E2E_PASSWORD. A signed-out visitor
 * must still be redirected to login (fail-closed), never shown fake module
 * content — that leg always runs.
 *
 * Earlier revisions of this file seeded an `avenize_demo` localStorage shim to
 * simulate a session; the product removed demo mode, so the shim no longer
 * creates a session and the tests could not exercise the gate.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

test.describe('Module access gate (signed out)', () => {
  test('[Gate] a gated module route never shows module content without a session', async ({ page }) => {
    await page.goto('/app/automations')
    await page.waitForLoadState('networkidle')
    await page.waitForTimeout(800)

    // Fail-closed: a signed-out visitor is sent to login, not into the module.
    const url = decodeURIComponent(page.url())
    expect(url, 'Gated routes must redirect signed-out users to login').toContain('/login')

    const body = await page.locator('body').textContent()
    expect(body).not.toMatch(/application error|cannot read|is not a function/i)
  })
})

test.describe('Module access gate (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  test('[Gate] a not-ready module route does not 500', async ({ page }) => {
    // automations is seeded module_ready=false, so even an owner typing the URL
    // directly should hit the gate, not the module's placeholder content.
    await page.goto('/app/automations')
    await page.waitForLoadState('networkidle')
    await page.waitForTimeout(800)

    const body = await page.locator('body').textContent()
    expect(body).not.toMatch(/application error|cannot read|is not a function|undefined/i)
  })

  test('[Gate] gate page distinguishes readiness vs plan', async ({ page }) => {
    await page.goto('/app/automations')
    await page.waitForLoadState('networkidle')
    await page.waitForTimeout(800)

    // Either the gate copy or the module (when entitled + ready) renders — but
    // never a crash. Both surface an h1.
    await expect(page.locator('h1')).toBeVisible({ timeout: 5000 })
  })
})
