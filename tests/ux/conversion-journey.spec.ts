import { test, expect } from '@playwright/test'

/**
 * Visitor-to-product conversion journey (public surface).
 *
 * This proves the whole path a real visitor takes, not just that a page renders:
 *   landing value proposition -> platform exploration -> a real feature workflow
 *   -> a conversion CTA that reaches signup.
 *
 * It runs locally against the dev server, so it stays reproducible while the
 * live authenticated browser checks are blocked (Cloudflare managed challenge).
 *
 * Every workflow step asserted here is a real lifecycle value from the
 * migrations (deals: prospect/qualified/proposal/negotiation/won; invoices:
 * draft/sent/overdue/paid; tasks: open/in_progress/waiting/resolved/closed).
 */

const FEATURES = [
  { path: '/features/crm/index.html', title: /customers & sales/i, realSteps: [/proposal/i, /negotiation/i, /won/i] },
  { path: '/features/finance/index.html', title: /money/i, realSteps: [/sent/i, /overdue/i, /paid/i] },
  { path: '/features/tasks/index.html', title: /tasks/i, realSteps: [/open/i, /in progress/i, /waiting/i] },
]

test.describe('Visitor-to-product conversion journey — public surface', () => {
  test('landing communicates the value proposition and offers a path to signup', async ({ page }) => {
    await page.goto('/')
    // Value proposition is above the fold.
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    // Primary conversion CTA reaches signup.
    const cta = page.getByRole('link', { name: /start with avenize/i }).first()
    await expect(cta).toBeVisible()
    await expect(cta).toHaveAttribute('href', '/signup')
    // Secondary conversion path reaches pricing.
    await expect(page.getByRole('link', { name: /pricing/i }).first()).toBeVisible()
  })

  test('landing exposes platform exploration that links to real feature areas', async ({ page }) => {
    await page.goto('/')
    const platform = page.locator('#platform')
    await expect(platform).toBeVisible()
    // The section links to the real static feature pages.
    // Each exploration link targets the real static feature page (served by the
    // Cloudflare Worker in production). Assert on the href, which is the
    // contract; the accessible name also carries the card copy.
    for (const href of ['/features/crm', '/features/finance', '/features/projects', '/features/people']) {
      await expect(platform.locator(`a[href="${href}"]`)).toBeVisible()
    }
  })

  for (const feature of FEATURES) {
    test(`${feature.path} shows a real workflow and a conversion path`, async ({ page }) => {
      await page.goto(feature.path)
      // Shared public shell.
      await expect(page.locator('header')).toBeVisible()
      await expect(page.locator('footer')).toBeVisible()
      // The workflow described is grounded in real lifecycle values.
      for (const step of feature.realSteps) {
        await expect(page.getByText(step).first()).toBeVisible()
      }
      // A conversion CTA reaches signup from the feature page itself.
      const cta = page.getByRole('link', { name: /get started/i }).first()
      await expect(cta).toHaveAttribute('href', '/signup')
    })
  }

  test('the full path from landing to signup completes without a dead end', async ({ page }) => {
    await page.goto('/')
    // The platform section points at the real feature page.
    const feature = page.locator('#platform').getByRole('link', { name: /customers & sales/i })
    await expect(feature).toHaveAttribute('href', '/features/crm')
    // Open the feature page (explicit index path locally; the Worker serves the
    // bare path in production) and convert from it.
    await page.goto('/features/crm/index.html')
    await page.getByRole('link', { name: /get started/i }).first().click()
    await expect(page).toHaveURL(/\/signup/)
    // Signup presents a real starting point, not a dead form.
    await expect(page.getByRole('heading', { name: /what brings you to avenize/i })).toBeVisible()
  })
})
