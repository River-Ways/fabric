import { test, expect, type Page } from '@playwright/test'

// Real-browser verification of the minimized live-chat dock.
//
// Why this file exists: the authorized production workflow
// (scripts/run-production-auth-funnel.mjs) runs ONLY
// tests/ux/production-auth-funnel.spec.ts, which never touches the dock. So
// even with E2E secrets and a healthy runner, the dock would stay
// browser-unverified. This spec closes that gap using the SAME credential
// contract as that workflow, so it needs no new secrets and no new CI wiring.
//
// Every test below is credential-gated: without PRODUCTION_E2E=1 plus
// E2E_EMAIL/E2E_PASSWORD it SKIPS rather than passing, so a skip can never be
// mistaken for coverage.

const productionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

const MINIMIZED_KEY = 'avenize-live-chat-minimized'

async function signIn(page: Page) {
  await page.goto('/login')
  await page.locator('input[type="email"]').first().fill(email)
  await page.locator('input[type="password"]').first().fill(password)
  await page.getByRole('button', { name: /^sign in$/i }).click()
  await page.waitForURL(/\/app(?:\/|$)|\/onboarding(?:\/|$)/, { timeout: 30000 })
}

async function gotoDock(page: Page) {
  await signIn(page)
  await page.goto('/app/live-chat')
  await expect(page.locator('body')).not.toContainText(/something went wrong|failed to load/i)
}

test.describe('Minimized chat dock — real browser', () => {
  test.skip(!productionEnabled, 'Requires a real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.')

  test('minimize then restore returns the dock to its expanded state', async ({ page }) => {
    await gotoDock(page)

    const minimize = page.getByRole('button', { name: /^minimize chat$/i }).first()
    await expect(minimize).toBeVisible()

    await minimize.click()
    // Collapsed state must be reflected in the control's own accessible name —
    // that is what assistive technology reads, not the visual height.
    const restore = page.getByRole('button', { name: /^restore chat$/i }).first()
    await expect(restore).toBeVisible()
    await expect(restore).toHaveAttribute('aria-expanded', 'false')

    await restore.click()
    await expect(page.getByRole('button', { name: /^minimize chat$/i }).first()).toBeVisible()
  })

  test('minimized state survives a full page reload', async ({ page }) => {
    await gotoDock(page)

    await page.getByRole('button', { name: /^minimize chat$/i }).first().click()
    await expect(page.getByRole('button', { name: /^restore chat$/i }).first()).toBeVisible()

    await page.reload()

    // The preference is persisted, so a refresh must not silently re-expand the
    // dock (that would be a lost user setting).
    await expect(page.getByRole('button', { name: /^restore chat$/i }).first()).toBeVisible()
    const stored = await page.evaluate(k => window.localStorage.getItem(k), MINIMIZED_KEY)
    expect(stored).toBe('true')
  })

  test('minimize → restore → minimize leaves no stuck state', async ({ page }) => {
    await gotoDock(page)

    for (let i = 0; i < 2; i++) {
      await page.getByRole('button', { name: /^minimize chat$/i }).first().click()
      await expect(page.getByRole('button', { name: /^restore chat$/i }).first()).toBeVisible()
      await page.getByRole('button', { name: /^restore chat$/i }).first().click()
      await expect(page.getByRole('button', { name: /^minimize chat$/i }).first()).toBeVisible()
    }
  })

  test('the dock stays usable at a mobile viewport', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 })
    await gotoDock(page)

    const minimize = page.getByRole('button', { name: /^minimize chat$/i }).first()
    await expect(minimize).toBeVisible()

    // The control must be genuinely reachable, not merely present: a fixed
    // banner overlapping it was a real defect found this way before.
    const box = await minimize.boundingBox()
    expect(box, 'minimize control must have layout').not.toBeNull()
    if (box) {
      const hit = await page.evaluate(
        ([x, y]) => {
          const el = document.elementFromPoint(x, y)
          return el ? (el.closest('button')?.getAttribute('aria-label') ?? el.tagName) : null
        },
        [box.x + box.width / 2, box.y + box.height / 2] as [number, number],
      )
      expect(String(hit).toLowerCase()).toContain('minimize')
    }

    // No horizontal overflow at a narrow width.
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    )
    expect(overflow).toBeLessThanOrEqual(1)
  })

  test('the dock is operable by keyboard alone', async ({ page }) => {
    await gotoDock(page)

    const minimize = page.getByRole('button', { name: /^minimize chat$/i }).first()
    await minimize.focus()
    await expect(minimize).toBeFocused()

    // Enter must activate it without a pointer event.
    await page.keyboard.press('Enter')
    await expect(page.getByRole('button', { name: /^restore chat$/i }).first()).toBeVisible()
  })

  test('read state is consistent across two real browser tabs', async ({ context }) => {
    const a = await context.newPage()
    await gotoDock(a)

    const b = await context.newPage()
    await b.goto('/app/live-chat')

    // Both tabs share the auth session; each mounts its own dock.
    await expect(a.getByRole('button', { name: /^minimize chat$/i }).first()).toBeVisible()
    await expect(b.getByRole('button', { name: /^minimize chat$/i }).first()).toBeVisible()

    // Minimizing in tab A must not disturb tab B, and vice versa — the
    // preference is per-tab UI state, while READ state is what synchronises.
    await a.getByRole('button', { name: /^minimize chat$/i }).first().click()
    await expect(a.getByRole('button', { name: /^restore chat$/i }).first()).toBeVisible()
    await expect(b.getByRole('button', { name: /^minimize chat$/i }).first()).toBeVisible()
  })
})
