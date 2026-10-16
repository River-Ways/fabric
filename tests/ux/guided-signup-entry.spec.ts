import { test, expect } from '@playwright/test'

/**
 * Guided signup entry (public surface). A visitor now chooses a starting point
 * before the credential form. This gate proves each path leads to the right
 * place and that the choice never itself grants access — the invite/join path
 * must explain that organization membership, not the selection, determines
 * permissions.
 */

test.describe('Guided signup entry — public surface', () => {
  test('offers distinct starting points without granting a role', async ({ page }) => {
    await page.goto('/signup')
    await expect(page.getByRole('heading', { name: /what brings you to avenize/i })).toBeVisible()
    await expect(page.getByRole('button', { name: /set up a workspace/i }).first()).toBeVisible()
    await expect(page.getByRole('button', { name: /join my organization/i }).first()).toBeVisible()
    // The choice is contextual only — access comes from membership.
    await expect(page.getByText(/membership and permissions always determine what you can access/i)).toBeVisible()
  })

  test('workspace path reaches the credential form', async ({ page }) => {
    await page.goto('/signup')
    await page.getByRole('button', { name: /set up a workspace/i }).first().click()
    await expect(page.locator('input[type="email"]').first()).toBeVisible()
    await expect(page.locator('input[type="password"]').first()).toBeVisible()
  })

  test('join path explains invitation-based access and never assigns a role', async ({ page }) => {
    await page.goto('/signup')
    await page.getByRole('button', { name: /join my organization/i }).first().click()
    await expect(page.getByRole('heading', { name: /your organization sets your access/i })).toBeVisible()
    await expect(page.getByText(/open the invitation link sent by your organization/i)).toBeVisible()
    await expect(page.getByText(/choosing a role here never grants access by itself/i)).toBeVisible()
    await expect(page.locator('a[href="/login"]').first()).toBeVisible()
  })
})
