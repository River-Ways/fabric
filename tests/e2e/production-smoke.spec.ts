import { test, expect } from '@playwright/test'

test.describe('Avenize production smoke', () => {
  test('production app is reachable', async ({ page }) => {
    const response = await page.goto('/')
    expect(response?.status()).toBeLessThan(400)
    await expect(page).toHaveTitle(/Avenize/i)
  })

  test('onboarding route is reachable before signup', async ({ page }) => {
    const response = await page.goto('/onboarding')
    expect(response?.status()).toBeLessThan(400)
    await expect(page.locator('body')).toContainText(/onboarding|business|get started|continue/i)
  })

  test('signup route is reachable', async ({ page }) => {
    const response = await page.goto('/signup')
    expect(response?.status()).toBeLessThan(400)
    await expect(page.locator('input[type="email"]')).toBeVisible()
  })

  test('login route is reachable', async ({ page }) => {
    const response = await page.goto('/login')
    expect(response?.status()).toBeLessThan(400)
    await expect(page.locator('input[type="email"]')).toBeVisible()
  })
})
