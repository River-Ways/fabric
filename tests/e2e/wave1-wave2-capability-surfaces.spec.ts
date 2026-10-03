import { test, expect } from '@playwright/test'

const protectedRoutes = [
  '/app/business-map',
  '/app/agent-organization',
  '/app/capabilities',
]

test.describe('Wave 1-3 capability route contracts', () => {
  for (const route of protectedRoutes) {
    test(`${route} is registered and protected`, async ({ page }) => {
      await page.goto(route)
      await expect(page).toHaveURL(/\/login\?redirect=/)
      expect(new URL(page.url()).searchParams.get('redirect')).toBe(route)
    })
  }
})
