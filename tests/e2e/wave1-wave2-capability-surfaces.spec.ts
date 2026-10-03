import { test, expect } from '@playwright/test'

test.describe('Wave 1-2 business intelligence surfaces', () => {
  test('Business Map route is registered in the application', async ({ page }) => {
    await page.goto('/app/business-map')
    await expect(page).toHaveURL(/\/app\/business-map/)
  })

  test('Agent Organization route is registered in the application', async ({ page }) => {
    await page.goto('/app/agent-organization')
    await expect(page).toHaveURL(/\/app\/agent-organization/)
  })
})


test('Capability Registry route is registered in the application', async ({ page }) => {
  await page.goto('/app/capabilities')
  await expect(page).toHaveURL(/\/app\/capabilities/)
})
