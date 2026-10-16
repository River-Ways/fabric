import { test, expect } from '@playwright/test'

/**
 * Homepage relationship map + pricing design refinement (public surface).
 * Locks the interactive map (keyboard/touch accessible, selected state and
 * live insight text) and the pricing page styling hook so a future edit cannot
 * silently regress them.
 */

test.describe('Homepage + pricing refinement — public surface', () => {
  test('relationship map is interactive, accessible and announces its insight', async ({ page }) => {
    await page.goto('/')
    await page.waitForLoadState('networkidle')

    const nodes = page.locator('.av-map-node')
    await expect(nodes.first()).toBeVisible()
    const count = await nodes.count()
    expect(count).toBeGreaterThan(1)

    // Real buttons, not decorative articles — reachable by keyboard.
    await expect(nodes.first()).toHaveJSProperty('tagName', 'BUTTON')

    const insight = page.locator('.av-map-insight')
    await expect(insight).toHaveAttribute('aria-live', 'polite')
    const firstInsight = await insight.locator('strong').first().textContent()

    await nodes.first().click()
    await expect(nodes.first()).toHaveAttribute('aria-pressed', 'true')

    const last = nodes.nth(count - 1)
    await last.click()
    await expect(last).toHaveAttribute('aria-pressed', 'true')
    await expect(nodes.first()).toHaveAttribute('aria-pressed', 'false')
    await expect(insight.locator('strong').first()).not.toHaveText(firstInsight ?? '')
  })

  test('pricing page applies its refinement class and keeps one clear heading', async ({ page }) => {
    await page.goto('/pricing')
    await page.waitForLoadState('networkidle')
    await expect(page.locator('.av-pricing-page')).toHaveCount(1)
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
  })
})
