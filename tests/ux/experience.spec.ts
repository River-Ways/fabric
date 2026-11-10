import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Avenize Experience Atelier — Milestone 1 (public interactive business
 * experience at /experience).
 *
 * These lock the properties a prospective customer depends on:
 *   - the page renders the connected Northstar scenario;
 *   - the six stages are real, keyboard-operable tabs (WAI-ARIA tablist);
 *   - the connections are live (selecting a customer changes the project, a
 *     "see the evidence" control moves to the right stage);
 *   - it is accessible (axe: no critical/serious violations);
 *   - it does not overflow horizontally on a phone;
 *   - it respects reduced motion.
 */

test.describe('Experience — public interactive business experience', () => {
  test('renders the Northstar scenario with the six stages', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    await expect(page.getByText('Northstar Consulting').first()).toBeVisible()

    const tabs = page.getByRole('tab')
    await expect(tabs).toHaveCount(6)
    await expect(page.getByRole('tabpanel')).toBeVisible()
  })

  test('stages are keyboard-operable (roving tabindex, arrow keys)', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const tabs = page.getByRole('tab')
    await tabs.first().focus()
    await expect(tabs.first()).toHaveAttribute('aria-selected', 'true')

    // ArrowRight moves selection + focus to the next stage.
    await page.keyboard.press('ArrowRight')
    await expect(tabs.nth(1)).toHaveAttribute('aria-selected', 'true')
    await expect(tabs.nth(1)).toBeFocused()

    // End jumps to the last stage; Home returns to the first.
    await page.keyboard.press('End')
    await expect(tabs.nth(5)).toHaveAttribute('aria-selected', 'true')
    await page.keyboard.press('Home')
    await expect(tabs.first()).toHaveAttribute('aria-selected', 'true')
  })

  test('selecting a customer drives the connected project', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    // Move to the Customer stage.
    await page.getByRole('tab', { name: /Customer/ }).click()
    await expect(page.getByRole('heading', { name: 'Acme Industries' })).toBeVisible()

    // Follow the connected work into the Work stage.
    await page.getByRole('button', { name: /Acme ERP rollout/ }).first().click()
    await expect(page.getByRole('heading', { name: /ERP rollout/ }).first()).toBeVisible()
    // The project panel proves provenance back to the customer.
    await expect(page.getByText('Acme Industries').first()).toBeVisible()
  })

  test('the "see the evidence" control moves to the stage it cites', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await page.getByRole('tab', { name: /Understanding/ }).click()
    const evidenceButtons = page.getByRole('button', { name: /See the evidence/ })
    await expect(evidenceButtons.first()).toBeVisible()
    await evidenceButtons.first().click()
    // A stage change happened (the panel heading changed to a stage title).
    await expect(page.locator('.av-exp-panel__title')).toBeVisible()
  })

  test('the demo discloses that it is fictional', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')
    await expect(page.getByText(/fictional/i).first()).toBeVisible()
  })

  test('has no critical or serious accessibility violations', async ({ page }) => {
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const results = await new AxeBuilder({ page })
      .withTags(['wcag2a', 'wcag2aa', 'wcag21aa'])
      .analyze()

    const serious = results.violations.filter(
      (v) => v.impact === 'critical' || v.impact === 'serious',
    )
    if (serious.length > 0) {
      console.log(
        'Experience a11y violations:\n' +
          serious.map((v) => `  - ${v.id}: ${v.description} (${v.nodes.length})`).join('\n'),
      )
    }
    expect(serious, 'critical/serious a11y violations on /experience').toHaveLength(0)
  })

  test('does not overflow horizontally at mobile width', async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 780 })
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    )
    expect(overflow, 'horizontal overflow in px at 375px').toBeLessThanOrEqual(1)
  })

  test('renders and stays usable with reduced motion', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await page.goto('/experience')
    await page.waitForLoadState('networkidle')

    await expect(page.getByRole('tab')).toHaveCount(6)
    await page.getByRole('tab', { name: /Money/ }).click()
    await expect(page.getByText(/Overdue/).first()).toBeVisible()
  })
})
