import { test, expect } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Accessibility tests using axe-core.
 * Critical and serious violations block the affected workflow.
 *
 * Public authentication surfaces always run. Authenticated product surfaces
 * require an explicitly supplied real member session.
 */

const sessionEnabled = process.env.PRODUCTION_E2E === '1'
const email = process.env.E2E_EMAIL?.trim() || ''
const password = process.env.E2E_PASSWORD || ''

const PUBLIC_PAGES = [
  { name: 'Login', path: '/login' },
  { name: 'Signup', path: '/signup' },
]

const AUTH_PAGES = [
  { name: 'Dashboard', path: '/app/dashboard' },
  { name: 'CRM', path: '/app/crm' },
]

async function assertNoBlockingA11yViolations(page: import('@playwright/test').Page, name: string) {
  const results = await new AxeBuilder({ page })
    .withTags(['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa'])
    .analyze()

  const blockingViolations = results.violations.filter(
    violation => violation.impact === 'critical' || violation.impact === 'serious'
  )

  if (blockingViolations.length > 0) {
    const details = blockingViolations
      .map(violation => `  - ${violation.id}: ${violation.description} (${violation.nodes.length} nodes)`)
      .join('\n')
    console.error(`Blocking accessibility violations on ${name}:\n${details}`)
  }

  expect(
    blockingViolations,
    `Serious or critical WCAG violations on ${name}`
  ).toHaveLength(0)
}

for (const pageConfig of PUBLIC_PAGES) {
  test(`[Accessibility] ${pageConfig.name} has no serious or critical WCAG violations`, async ({ page }) => {
    await page.goto(pageConfig.path)
    await page.waitForLoadState('networkidle')
    await assertNoBlockingA11yViolations(page, pageConfig.name)
  })
}

test.describe('Accessibility (authenticated product)', () => {
  test.skip(
    !sessionEnabled,
    'Requires an explicitly enabled real member session; set PRODUCTION_E2E=1 with E2E_EMAIL/E2E_PASSWORD.'
  )

  test.beforeEach(async ({ page }) => {
    if (!email || !password) {
      throw new Error('E2E_EMAIL and E2E_PASSWORD are required when PRODUCTION_E2E=1.')
    }

    await page.goto('/login')
    await page.locator('input[type="email"]').fill(email)
    await page.locator('input[type="password"]').fill(password)
    await page.getByRole('button', { name: /^sign in$/i }).click()
    await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
  })

  for (const pageConfig of AUTH_PAGES) {
    test(`[Accessibility] ${pageConfig.name} has no serious or critical WCAG violations`, async ({ page }) => {
      await page.goto(pageConfig.path)
      await page.waitForLoadState('networkidle')
      await assertNoBlockingA11yViolations(page, pageConfig.name)
    })
  }
})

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
