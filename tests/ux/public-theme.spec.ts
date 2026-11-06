import { test, expect } from '@playwright/test'

test.describe('Public marketing theme', () => {
  test('homepage follows the visitor system colour preference', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'dark' })
    await page.goto('/')
    await expect(page.locator('html')).toHaveClass(/\bdark\b/)

    await page.keyboard.press('Tab')
    const skipLink = page.getByRole('link', { name: /skip to main content/i })
    await expect(skipLink).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(page.locator('#avenize-public-main')).toBeFocused()

    const heroText = await page.locator('.av-home-hero').evaluate(
      (element) => getComputedStyle(element).color,
    )
    expect(heroText).toBe('rgb(244, 246, 241)')

    await page.emulateMedia({ colorScheme: 'light' })
    await expect(page.locator('html')).not.toHaveClass(/\bdark\b/)
  })
})
