import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * /experience — the real-customer product explorer.
 *
 * These lock the properties a prospective customer depends on:
 *   - it explains real capabilities and names real modules;
 *   - the five areas are real, keyboard-operable tabs (WAI-ARIA tablist);
 *   - it says plainly that there is no demo data and the workspace starts
 *     empty — the product-direction decision this page must never reverse;
 *   - registration is the clear next step;
 *   - it is accessible (axe: no critical/serious violations);
 *   - it does not overflow horizontally on a phone;
 *   - it respects reduced motion.
 */

test.describe('Experience — real-customer product explorer', () => {
  test('renders the explorer with the capability areas as tabs', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    await expect(page.getByText('Explore Avenize before you sign up.').first()).toBeVisible()

    const tabs = page.getByRole('tab')
    await expect(tabs).toHaveCount(5)
    await expect(page.getByRole('tabpanel')).toBeVisible()
  })

  test('stages are keyboard-operable (roving tabindex, arrow keys)', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const tabs = page.getByRole('tab')
    await tabs.first().focus()
    await expect(tabs.first()).toBeFocused()

    await page.keyboard.press('ArrowRight')
    await expect(tabs.nth(1)).toHaveAttribute('aria-selected', 'true')
    await expect(tabs.nth(1)).toBeFocused()

    await page.keyboard.press('End')
    await expect(tabs.nth(4)).toHaveAttribute('aria-selected', 'true')

    await page.keyboard.press('Home')
    await expect(tabs.nth(0)).toHaveAttribute('aria-selected', 'true')
    await expect(tabs.nth(0)).toBeFocused()
  })

  test('the panel follows the selected stage', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await page.getByRole('tab', { name: /Controlling the money/i }).click()
    const panel = page.getByRole('tabpanel')
    await expect(panel).toContainText(/invoices/i)
    await expect(panel).toContainText(/Finance/i)
  })

  test('names real modules and never claims a fabricated business', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const body = (await page.locator('body').innerText()).toLowerCase()
    // The no-demo-data decision is stated to the visitor, and no fabricated
    // business is claimed anywhere on the page.
    expect(body).toContain('no demo data')
    expect(body).not.toContain('northstar')
    expect(body).not.toContain('acme industries')

    // Each area names the real modules that deliver it (labels come from the
    // live catalog, not a hardcoded copy).
    await page.getByRole('tab', { name: /Winning customers/i }).click()
    await expect(page.getByRole('tabpanel')).toContainText('CRM')

    await page.getByRole('tab', { name: /Controlling the money/i }).click()
    await expect(page.getByRole('tabpanel')).toContainText('Finance')
    await expect(page.getByRole('tabpanel')).toContainText('Payments')
  })

  test('shows the honest empty state and makes registration the next step', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await expect(page.getByRole('heading', { name: /Ready to see it with your own data/i })).toBeVisible()
    const createLink = page.getByRole('link', { name: /Create your business/i })
    await expect(createLink).toBeVisible()
    await expect(createLink).toHaveAttribute('href', '/signup')
  })

  test('has no critical or serious accessibility violations', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const results = await new AxeBuilder({ page })
      .withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'])
      .analyze()

    const serious = results.violations.filter(
      (violation) => violation.impact === 'critical' || violation.impact === 'serious',
    )
    if (serious.length > 0) {
      // eslint-disable-next-line no-console
      console.log(
        'Experience a11y violations:',
        serious.map((violation) => `${violation.id}: ${violation.help} (${violation.nodes.length})`),
      )
    }
    expect(serious).toHaveLength(0)
  })

  test('does not overflow horizontally at mobile width', async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 780 })
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    )
    expect(overflow).toBeLessThanOrEqual(1)
  })

  test('renders and stays usable with reduced motion', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await expect(page.getByRole('tabpanel')).toBeVisible()
    await page.getByRole('tab').nth(1).click()
    await expect(page.getByRole('tab').nth(1)).toHaveAttribute('aria-selected', 'true')
  })
})
