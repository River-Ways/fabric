import { test, expect } from '@playwright/test'

/**
 * Public-route resilience smoke test.
 * Chromium uses CDP slow-3G emulation; WebKit gets deterministic per-request
 * latency so the same journey is covered on Mobile Safari without CDP.
 */
test('login remains usable on a slow mobile connection', async ({ page, browserName }) => {
  test.setTimeout(90000)
  await page.route('**/*', async (route) => {
    await new Promise((resolve) => setTimeout(resolve, 250))
    await route.continue()
  })

  if (browserName === 'chromium') {
    const session = await page.context().newCDPSession(page)
    await session.send('Network.enable')
    await session.send('Network.emulateNetworkConditions', {
      offline: false,
      latency: 400,
      downloadThroughput: (400 * 1024) / 8,
      uploadThroughput: (400 * 1024) / 8,
      connectionType: 'cellular3g',
    })
  }

  await page.goto('/login', { waitUntil: 'domcontentloaded', timeout: 60000 })

  // The login form must remain usable even while later requests are delayed.
  await expect(page.locator('input[type="email"]')).toBeVisible({ timeout: 45000 })
  await expect(page.locator('input[type="password"]')).toBeVisible({ timeout: 45000 })
  await expect(page.getByRole('button', { name: /^sign in$/i })).toBeVisible({ timeout: 45000 })
})
