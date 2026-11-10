import { test, expect } from '@playwright/test'

test('landing workflow map is clearly illustrative and contains no fabricated business data', async ({ page }) => {
  await page.goto('/')
  await page.waitForLoadState('networkidle')

  const map = page.locator('.av-business-map')
  await expect(map).toBeVisible()
  await expect(page.locator('.av-map-note')).toContainText(/illustrative/i)

  const text = (await map.innerText()).toLowerCase()
  expect(text).not.toContain('acme')
  expect(text).not.toContain('ada')
  expect(text).not.toMatch(/₦\s?\d/)
  expect(text).not.toMatch(/\b\d[\d.,]*\s?(m|k|bn)\b/)

  await expect(map).toContainText('Customer')
  await expect(map).toContainText('Money')
  await expect(page.locator('.av-map-node').first()).toHaveAttribute('aria-pressed')
})
