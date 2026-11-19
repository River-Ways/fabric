import { expect, test } from '@playwright/test'

test('public pricing switches currency and billing using the published catalog', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  const navScriptResponse = page.waitForResponse((response) => response.url().endsWith('/marketing/homepage.js'))
  const scriptResponse = page.waitForResponse((response) => response.url().endsWith('/pricing/pricing.js'))
  const response = await page.goto('/pricing', { waitUntil: 'domcontentloaded' })
  expect(response?.status()).toBe(200)
  expect((await scriptResponse).status()).toBe(200)
  expect((await navScriptResponse).status()).toBe(200)

  const menuToggle = page.getByRole('button', { name: 'Open navigation' })
  const mainNavigation = page.getByRole('navigation', { name: 'Main navigation' })
  await expect(menuToggle).toBeVisible()
  await expect(mainNavigation).toBeHidden()
  await menuToggle.click()
  await expect(mainNavigation.getByRole('link', { name: 'How it works' })).toBeVisible()
  await page.keyboard.press('Escape')
  await expect(mainNavigation).toBeHidden()
  await expect(menuToggle).toBeFocused()

  const firstCard = page.locator('.pricing-card[data-plan="starter"]')
  const price = firstCard.locator('[data-price-value]')
  const billed = firstCard.locator('[data-price-billed]')

  await expect(price).toContainText('15,000')
  await expect(firstCard.locator('[data-price-period]')).toHaveText('/month')
  await expect(billed).toContainText('15,000')
  await expect(firstCard.getByRole('link')).toHaveAttribute('href', 'https://app.avenize.com/pricing?currency=NGN&billing=monthly')

  const usd = page.getByRole('button', { name: 'International · USD' })
  await usd.click()
  await expect(usd).toHaveAttribute('aria-pressed', 'true')
  await expect(price).toContainText('19')
  await expect(billed).toContainText('19')

  const yearly = page.getByRole('button', { name: /Yearly/ })
  await yearly.click()
  await expect(yearly).toHaveAttribute('aria-pressed', 'true')
  await expect(price).toContainText('16')
  await expect(firstCard.locator('[data-price-period]')).toHaveText('/month equivalent')
  await expect(billed).toContainText('190')
  await expect(billed).toContainText('Save 2 months')
  await expect(page).toHaveURL(/currency=USD&billing=yearly/)
  await expect(firstCard.getByRole('link')).toHaveAttribute('href', 'https://app.avenize.com/pricing?currency=USD&billing=yearly')

  const ngn = page.getByRole('button', { name: 'Nigeria · NGN' })
  await ngn.click()
  await expect(price).toContainText('12,500')
  await expect(billed).toContainText('150,000')
  await expect(billed).toContainText('7.5% VAT')
  await expect(page).toHaveURL(/currency=NGN&billing=yearly/)

  const monthly = page.getByRole('button', { name: 'Monthly' })
  await monthly.click()
  await expect(price).toContainText('15,000')
  await expect(firstCard.locator('[data-price-period]')).toHaveText('/month')
  await expect(billed).toContainText('15,000')
  await expect(page).toHaveURL(/currency=NGN&billing=monthly/)
})

test('public pricing controls expose keyboard focus and no inline script dependency', async ({ page }) => {
  const pageErrors: string[] = []
  page.on('pageerror', (error) => pageErrors.push(error.message))
  await page.goto('/pricing', { waitUntil: 'domcontentloaded' })

  const currency = page.getByRole('button', { name: 'International · USD' })
  await currency.focus()
  await expect(currency).toBeFocused()
  await page.keyboard.press('Enter')
  await expect(currency).toHaveAttribute('aria-pressed', 'true')
  expect(pageErrors).toEqual([])
})
