import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Accessibility release gate.
 *
 * Serious and critical axe violations are hard failures: logging them or using
 * soft assertions lets an inaccessible experience pass CI.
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

    const results = await new AxeBuilder({ page })
      .withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa'])
      .analyze()

    const releaseBlocking = results.violations.filter(
      violation => violation.impact === 'critical' || violation.impact === 'serious',
    )

    expect(
      releaseBlocking.map(({ id, impact, nodes }) => ({
        id,
        impact,
        affectedNodes: nodes.map(node => node.target),
      })),
      `Serious or critical accessibility violations on ${pageConfig.name}`,
    ).toEqual([])
  })
}

test('[Accessibility] document language is present and valid', async ({ page }) => {
  await page.goto('/')
  const htmlLang = await page.locator('html').getAttribute('lang')
  expect(htmlLang).toBeTruthy()
  expect(htmlLang).toMatch(/^[a-z]{2,3}(-[A-Z]{2})?$/)
})

test('[Accessibility] every visible form input has a programmatic accessible name', async ({ page }) => {
  await page.goto('/login')

  const inputs = page.locator('input:not([type="hidden"]):visible')
  const count = await inputs.count()

  for (let index = 0; index < count; index++) {
    const input = inputs.nth(index)
    const type = await input.getAttribute('type')
    if (type === 'submit' || type === 'button') continue

    const accessibleName = await input.evaluate((element) => {
      const field = element as HTMLInputElement
      const ariaLabel = field.getAttribute('aria-label')?.trim()
      const labelledBy = field.getAttribute('aria-labelledby')
      const labelledByResolves = labelledBy
        ? labelledBy.split(/\s+/).every(id => Boolean(document.getElementById(id)))
        : false

      return Boolean(
        (field.labels && field.labels.length > 0)
        || ariaLabel
        || (labelledBy && labelledByResolves),
      )
    })

    expect(
      accessibleName,
      `Visible input ${index} (${type || 'text'}) must have a real label or accessible name; placeholder text is not a label`,
    ).toBe(true)
  }
})
