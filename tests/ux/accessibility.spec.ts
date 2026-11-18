import { test, expect, type Page } from '@playwright/test'
import AxeBuilder from '@axe-core/playwright'

/**
 * Accessibility release gate.
 *
 * Serious and critical axe violations are hard failures. Authenticated routes
 * must be tested with a real member session; a signed-out redirect to /login
 * must never be mistaken for a passing Dashboard or CRM scan.
 */
const PUBLIC_PAGES = [
  { name: 'Login', path: '/login' },
  { name: 'Signup entry', path: '/signup' },
]

const AUTHENTICATED_PAGES = [
  { name: 'Workspace home', path: '/app' },
  { name: 'Dashboard', path: '/app/home' },
  { name: 'CRM', path: '/app/crm' },
  { name: 'Leads', path: '/app/leads' },
  { name: 'Projects', path: '/app/projects' },
  { name: 'Tasks', path: '/app/tasks' },
  { name: 'Finance', path: '/app/finance' },
  { name: 'Accounting', path: '/app/accounting' },
  { name: 'Invoices', path: '/app/invoices' },
  { name: 'Payments', path: '/app/payments' },
  { name: 'HR', path: '/app/hr' },
  { name: 'People', path: '/app/people' },
  { name: 'Recruitment', path: '/app/recruitment' },
  { name: 'Payroll', path: '/app/payroll' },
  { name: 'Approvals', path: '/app/approvals' },
  { name: 'Procurement', path: '/app/procurement' },
  { name: 'Inventory', path: '/app/inventory' },
  { name: 'Campaigns', path: '/app/campaigns' },
  { name: 'Time tracking', path: '/app/time' },
  { name: 'Meetings', path: '/app/meetings' },
]

const sessionEnabled = process.env.STAGING_E2E === '1'
const email = process.env.STAGING_E2E_EMAIL?.trim() || ''
const password = process.env.STAGING_E2E_PASSWORD || ''
const WCAG_TAGS = ['wcag2a', 'wcag2aa', 'wcag21aa', 'wcag22aa']

async function signIn(page: Page) {
  if (!email || !password) {
    throw new Error('STAGING_E2E_EMAIL and STAGING_E2E_PASSWORD are required for authenticated accessibility checks.')
  }

  await page.goto('/login')
  await page.locator('input[type="email"]').fill(email)
  await page.locator('input[type="password"]').fill(password)
  await page.getByRole('button', { name: /^sign in$/i }).click()
  await page.waitForURL(/\/app(?:\/|$)/, { timeout: 30000 })
}

async function assertNoSeriousOrCriticalViolations(page: Page, pageName: string) {
  const results = await new AxeBuilder({ page }).withTags(WCAG_TAGS).analyze()
  const releaseBlocking = results.violations.filter(
    violation => violation.impact === 'critical' || violation.impact === 'serious',
  )

  expect(
    releaseBlocking.map(({ id, impact, nodes }) => ({
      id,
      impact,
      affectedNodes: nodes.map(node => node.target),
    })),
    `Serious or critical accessibility violations on ${pageName}`,
  ).toEqual([])
}

async function assertVisibleFormControlsHaveAccessibleNames(page: Page, pageName: string) {
  const controls = page.locator('input:not([type="hidden"]):visible, select:visible, textarea:visible')
  const count = await controls.count()
  expect(count, `${pageName} must expose visible form controls`).toBeGreaterThan(0)

  for (let index = 0; index < count; index++) {
    const control = controls.nth(index)
    const type = await control.getAttribute('type')
    const accessibleName = await control.evaluate((element) => {
      const field = element as HTMLInputElement
      const hasVisibleLabel = Array.from(field.labels || []).some(
        label => Boolean(label.textContent?.trim()),
      )
      const ariaLabel = field.getAttribute('aria-label')?.trim()
      const labelledBy = field.getAttribute('aria-labelledby')
      const labelledByHasText = labelledBy
        ? labelledBy.split(/\s+/).every(id =>
            Boolean(document.getElementById(id)?.textContent?.trim()),
          )
        : false

      return hasVisibleLabel || Boolean(ariaLabel) || labelledByHasText
    })

    expect(
      accessibleName,
      `${pageName} visible control ${index} (${type || 'select/text'}) must have a non-empty label or accessible name; placeholder text is not a label`,
    ).toBe(true)
  }
}

test.describe('Accessibility (public routes)', () => {
  for (const pageConfig of PUBLIC_PAGES) {
    test(`[Accessibility] ${pageConfig.name} has no serious or critical WCAG violations`, async ({ page }) => {
      const response = await page.goto(pageConfig.path)
      expect(response?.status(), `${pageConfig.path} must return HTTP 200`).toBe(200)
      await expect(page.getByRole('heading', { level: 1 }).first()).toBeVisible()
      await assertNoSeriousOrCriticalViolations(page, pageConfig.name)
    })
  }

  test('[Accessibility] signup workspace form has labelled controls and no serious or critical WCAG violations', async ({ page }) => {
    await page.goto('/signup')
    await page.getByRole('button', { name: 'Set up a workspace' }).click()
    await expect(page.getByRole('heading', { name: 'Set up your business' })).toBeVisible()
    await assertVisibleFormControlsHaveAccessibleNames(page, 'Signup workspace form')
    await assertNoSeriousOrCriticalViolations(page, 'Signup workspace form')
  })

  test('[Accessibility] login form controls have non-empty programmatic accessible names', async ({ page }) => {
    await page.goto('/login')
    await assertVisibleFormControlsHaveAccessibleNames(page, 'Login form')
  })

  test('[Accessibility] aria-labelledby resolves multiple ID references', async ({ page }) => {
    await page.setContent(`
      <main>
        <span id="control-name">Workspace name</span>
        <span id="control-context">Required</span>
        <input id="workspace-name" aria-labelledby="control-name control-context" />
      </main>
    `)
    await assertVisibleFormControlsHaveAccessibleNames(page, 'multi-ID aria-labelledby fixture')
  })

  test('[Accessibility] document language is present and valid', async ({ page }) => {
    const response = await page.goto('/')
    expect(response?.status()).toBe(200)
    const htmlLang = await page.locator('html').getAttribute('lang')
    expect(htmlLang).toBeTruthy()
    expect(htmlLang).toMatch(/^[a-z]{2,3}(-[A-Z]{2})?$/)
  })
})

test.describe('Accessibility (authenticated app routes)', () => {
  test.skip(
    !sessionEnabled,
    'Requires an isolated staging member session; set STAGING_E2E=1 with STAGING_E2E_EMAIL/STAGING_E2E_PASSWORD.',
  )

  test.beforeEach(async ({ page }) => {
    await signIn(page)
  })

  for (const pageConfig of AUTHENTICATED_PAGES) {
    test(`[Accessibility] ${pageConfig.name} has no serious or critical WCAG violations`, async ({ page }) => {
      const response = await page.goto(pageConfig.path)
      expect(response?.status(), `${pageConfig.path} must return HTTP 200`).toBe(200)
      expect(
        new URL(page.url()).pathname,
        `${pageConfig.name} must render its authenticated route, not the signed-out login redirect`,
      ).toBe(pageConfig.path)
      await expect(page.locator('main, [role="main"]')).toBeVisible()
      await expect(page.getByRole('heading', { level: 1 }).first()).toBeVisible()
      await assertNoSeriousOrCriticalViolations(page, pageConfig.name)
    })
  }
})
