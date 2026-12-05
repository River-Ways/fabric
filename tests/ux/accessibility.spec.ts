import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Accessibility tests using axe-core.
 * Critical and serious violations block the affected workflow.
 */

const PAGES_TO_TEST = [
  { name: 'Dashboard', path: '/app/dashboard' },
  { name: 'CRM', path: '/app/crm' },
  { name: 'Login', path: '/login' },
  { name: 'Signup', path: '/signup' },
]

for (const pageConfig of PAGES_TO_TEST) {
  test(`[Accessibility] ${pageConfig.name} has no serious or critical WCAG violations`, async ({ page }) => {
    await page.goto(pageConfig.path)
    await page.waitForLoadState('networkidle')

    const accessibilityScanResults = await new AxeBuilder({ page })
      .withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa'])
      .analyze()

    const blockingViolations = accessibilityScanResults.violations.filter(
      violation => violation.impact === 'critical' || violation.impact === 'serious'
    )

    if (blockingViolations.length > 0) {
      const violationsText = blockingViolations
        .map(violation => `  - ${violation.id}: ${violation.description} (${violation.nodes.length} nodes)`)
        .join('\\n')

      console.error(`Blocking accessibility violations on ${pageConfig.name}:\\n${violationsText}`)
    }

    expect(
      blockingViolations,
      `Serious or critical accessibility violations on ${pageConfig.name}`
    ).toHaveLength(0)
  })
}

test('[Accessibility] Document declares a language', async ({ page }) => {
  await page.goto('/')
  const htmlLang = await page.locator('html').getAttribute('lang')
  expect(htmlLang?.trim()).toBeTruthy()
})

test('[Accessibility] Login inputs have programmatic labels', async ({ page }) => {
  await page.goto('/login')

  const inputs = page.locator('input:not([type="hidden"]):not([type="submit"]):not([type="button"])')
  const inputCount = await inputs.count()

  for (let i = 0; i < inputCount; i++) {
    const input = inputs.nth(i)
    const hasProgrammaticLabel = await input.evaluate((element) => {
      const field = element as HTMLInputElement
      const hasAssociatedLabel = Boolean(field.labels && field.labels.length > 0)
      const hasAriaLabel = Boolean(field.getAttribute('aria-label')?.trim())
      const hasAriaLabelledBy = Boolean(field.getAttribute('aria-labelledby')?.trim())
      return hasAssociatedLabel || hasAriaLabel || hasAriaLabelledBy
    })

    expect(
      hasProgrammaticLabel,
      `Login input ${i} must have an associated label, aria-label, or aria-labelledby; placeholders and IDs alone are insufficient`
    ).toBe(true)
  }
})
