import { test, expect } from '@playwright/test'

/**
 * Gap-fill module tests — verify the pages built to close the docs-vs-codebase
 * audit gaps render and don't 404: Executive Cockpit, Company Wall, Market
 * Index, Legal, Procurement RFQ, Organizational Memory, Reality Gap, Self-Audit.
 *
 * These modules live behind the authenticated shell, so the checks are opt-in
 * via PRODUCTION_E2E=1 + E2E_EMAIL/E2E_PASSWORD, matching
 * production-auth-funnel.spec.ts. This file previously seeded an `avenize_demo`
 * localStorage shim; the product removed demo mode, so the shim no longer
 * creates a session.
 *
 * A signed-out leg always runs: these protected routes must fail closed to
 * login rather than leaking module content.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

const NEW_PAGES = [
  { name: 'Executive Cockpit', path: '/app/cockpit' },
  { name: 'Company Wall', path: '/app/wall' },
  { name: 'Market Index', path: '/app/market' },
  { name: 'Legal', path: '/app/legal' },
  { name: 'Procurement', path: '/app/procurement' },
  { name: 'Organizational Memory', path: '/app/memory' },
  { name: 'Reality Gap', path: '/app/reality-gap' },
  { name: 'Self-Audit', path: '/app/self-audit' },
]

test.describe('Gap-fill modules (signed out)', () => {
  test('[Gap-fill] protected module routes fail closed to login', async ({ page }) => {
    for (const p of NEW_PAGES) {
      await page.goto(p.path)
      await page.waitForLoadState('networkidle')
      const url = decodeURIComponent(page.url())
      expect(url, `${p.name} (${p.path}) must redirect signed-out users to login`).toContain('/login')
    }
  })
})

test.describe('Gap-fill modules (authenticated)', () => {
  test.skip(!sessionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test.beforeEach(async ({ page }) => {
    if (!email || !password) throw new Error('E2E_EMAIL and E2E_PASSWORD are required.')
    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  for (const p of NEW_PAGES) {
    test(`[Gap-fill] ${p.name} renders without 404`, async ({ page }) => {
      await page.goto(p.path)
      await page.waitForLoadState('networkidle')
      await page.waitForTimeout(500)

      const notFound = await page.getByText(/page not found|404/i).isVisible().catch(() => false)
      expect(notFound, `${p.name} should not 404`).toBe(false)

      await expect(page.locator('h1'), `${p.name} should render a heading`).toBeVisible({ timeout: 5000 })
    })
  }

  test('[Gap-fill] Executive Cockpit has CEO/CFO/COO lens switcher', async ({ page }) => {
    await page.goto('/app/cockpit')
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /Executive Cockpit/i })).toBeVisible({ timeout: 5000 })
    await expect(page.getByRole('button', { name: /CEO/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /CFO/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /COO/i })).toBeVisible()
  })

  test('[Gap-fill] Legal has contract/case/obligation tabs', async ({ page }) => {
    await page.goto('/app/legal')
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /Legal/i })).toBeVisible({ timeout: 5000 })
    await expect(page.getByRole('button', { name: /contracts/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /cases/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /obligations/i })).toBeVisible()
    await page.getByRole('button', { name: /^New$/i }).click()
    await expect(page.getByText('CRM Contact (optional)')).toBeVisible()
    await expect(page.locator('select').filter({ has: page.locator('option', { hasText: 'No CRM contact linked' }) })).toBeVisible()
  })

  test('[Gap-fill] Finance invoice form offers an optional CRM contact link', async ({ page }) => {
    await page.goto('/app/finance')
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /Finance & Invoicing/i })).toBeVisible({ timeout: 5000 })
    await page.getByRole('button', { name: /New Invoice/i }).first().click()
    await expect(page.getByText('CRM Contact (optional)')).toBeVisible()
    await expect(page.locator('select').filter({ has: page.locator('option', { hasText: 'No CRM contact linked' }) })).toBeVisible()
  })

  test('[Gap-fill] Company Wall shows filter tabs', async ({ page }) => {
    await page.goto('/app/wall')
    await page.waitForLoadState('networkidle')
    await expect(page.getByRole('heading', { name: /Company Wall/i })).toBeVisible({ timeout: 5000 })
    await expect(page.getByRole('button', { name: /Recognition/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /Announcements/i })).toBeVisible()
  })
})
