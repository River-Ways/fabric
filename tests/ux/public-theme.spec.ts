import { test, expect } from '@playwright/test'

test.describe('Public marketing theme', () => {
  test('static homepage has the global proposition, keyboard access and system dark mode', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'light' })
    await page.goto('/marketing/index.html')

    await expect(page).toHaveTitle(/State of the Business in Seconds/i)
    await expect(page.getByRole('heading', { name: /State of the business\. In seconds\./i })).toBeVisible()

    const lightBackground = await page.locator('.home-hero').evaluate(
      (element) => getComputedStyle(element).backgroundImage,
    )

    await page.emulateMedia({ colorScheme: 'dark' })
    const darkBackground = await page.locator('.home-hero').evaluate(
      (element) => getComputedStyle(element).backgroundImage,
    )
    expect(darkBackground).not.toBe(lightBackground)

    await page.keyboard.press('Tab')
    const skipLink = page.getByRole('link', { name: /skip to main content/i })
    await expect(skipLink).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(page.locator('#main-content')).toBeFocused()
  })
})
