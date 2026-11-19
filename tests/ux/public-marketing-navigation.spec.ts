import { expect, test } from '@playwright/test'

test('public marketing homepage has a keyboard-accessible mobile navigation', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 })
  const scriptResponse = page.waitForResponse((response) =>
    response.url().endsWith('/marketing/homepage.js'),
  )
  const response = await page.goto('/marketing/index.html', { waitUntil: 'domcontentloaded' })
  expect(response?.status()).toBe(200)
  expect((await scriptResponse).status()).toBe(200)

  const toggle = page.getByRole('button', { name: 'Open navigation' })
  const navigation = page.getByRole('navigation', { name: 'Main navigation' })
  await expect(toggle).toBeVisible()
  await expect(navigation).toBeHidden()

  await toggle.click()
  await expect(toggle).toHaveAttribute('aria-expanded', 'true')
  await expect(page.getByRole('button', { name: 'Close navigation' })).toBeVisible()
  await expect(navigation.getByRole('link', { name: 'Platform' })).toBeVisible()
  await expect(navigation.getByRole('link', { name: 'How it works' })).toBeVisible()
  await expect(navigation.getByRole('link', { name: 'Pricing' })).toBeVisible()
  await expect(navigation.getByRole('link', { name: 'Security' })).toBeVisible()

  await page.keyboard.press('Escape')
  await expect(navigation).toBeHidden()
  await expect(toggle).toHaveAttribute('aria-expanded', 'false')
  await expect(toggle).toBeFocused()
})

test('public marketing relationship map remains interactive under the production CSP', async ({ page }) => {
  const cspErrors: string[] = []
  page.on('console', (message) => {
    if (message.type() === 'error' && /Refused to execute inline script/i.test(message.text())) {
      cspErrors.push(message.text())
    }
  })

  await page.goto('/marketing/index.html', { waitUntil: 'domcontentloaded' })
  const work = page.locator('.relationship-node[data-topic="work"]')
  await work.click()
  await expect(page.locator('#insight-title')).toHaveText('Projects reveal their dependencies.')
  await expect(page.locator('#insight-copy')).toContainText('milestones, blockers and owners')
  await expect(work).toHaveAttribute('aria-pressed', 'true')
  expect(cspErrors).toEqual([])
})
