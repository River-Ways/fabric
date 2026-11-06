import { test, expect } from '@playwright/test'

test.describe('Public marketing theme', () => {
  test('homepage follows the visitor system colour preference', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'dark' })
    await page.goto('/')
    await expect(page.locator('html')).toHaveClass(/\bdark\b/)

    const heroText = await page.locator('.av-home-hero').evaluate(
      (element) => getComputedStyle(element).color,
    )
    expect(heroText).toBe('rgb(244, 246, 241)')

    await page.emulateMedia({ colorScheme: 'light' })
    await expect(page.locator('html')).not.toHaveClass(/\bdark\b/)
  })
})
