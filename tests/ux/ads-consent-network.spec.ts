import { expect, test } from '@playwright/test'

test.describe('Meta Pixel consent network boundary', () => {
  test('loads only after marketing opt-in and revokes after withdrawal', async ({ page, browserName }) => {
    test.skip(browserName !== 'chromium', 'The deterministic script stub is exercised in Chromium only.')

    const pixelRequests: string[] = []

    await page.route('https://connect.facebook.net/en_US/fbevents.js', async (route) => {
      pixelRequests.push(route.request().url())
      await route.fulfill({
        status: 200,
        contentType: 'application/javascript',
        body: `
          const calls = window.__avenizeFbqCalls || [];
          const pending = Array.isArray(window.fbq && window.fbq.queue) ? window.fbq.queue.splice(0) : [];
          if (window.fbq) {
            window.fbq.callMethod = function(...args) { calls.push(args); };
            for (const args of pending) window.fbq.callMethod.apply(window.fbq, args);
          }
        `,
      })
    })
    await page.route('https://www.googletagmanager.com/gtm.js**', (route) =>
      route.fulfill({ status: 200, contentType: 'application/javascript', body: '' }),
    )

    await page.addInitScript(() => {
      const calls: unknown[][] = []
      const fbq = ((...args: unknown[]) => {
        const current = fbq as typeof fbq & { callMethod?: (...values: unknown[]) => void; queue: unknown[][] }
        if (typeof current.callMethod === 'function') current.callMethod.apply(current, args)
        else current.queue.push(args)
      }) as ((...args: unknown[]) => void) & { callMethod?: (...args: unknown[]) => void; queue: unknown[][] }
      fbq.queue = []
      ;(window as any).fbq = fbq
      ;(window as any)._fbq = fbq
      ;(window as any).__avenizeFbqCalls = calls
    })

    await page.goto('/pricing')
    await expect(page.getByRole('button', { name: /customize/i })).toBeVisible()
    expect(pixelRequests).toHaveLength(0)

    // Analytics-only consent may load the Google container, but never the Meta Pixel.
    await page.getByRole('button', { name: /customize/i }).click()
    await page.getByRole('switch', { name: /analytics cookies/i }).click()
    await page.getByRole('button', { name: /save preferences/i }).click()
    await page.waitForTimeout(400)
    expect(pixelRequests).toHaveLength(0)

    // Marketing opt-in is the only action that may request fbevents.js.
    await page.evaluate(() => window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences')))
    await page.getByRole('switch', { name: /marketing cookies/i }).click()
    await page.getByRole('button', { name: /save preferences/i }).click()
    await expect.poll(() => pixelRequests.length).toBe(1)

    await expect.poll(async () => {
      const calls = await page.evaluate(() => (window as any).__avenizeFbqCalls as unknown[][])
      return calls.some(([command, event]) => command === 'track' && event === 'PageView')
    }).toBe(true)

    // Withdrawal must place revoke after the last track call.
    await page.evaluate(() => window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences')))
    await page.getByRole('switch', { name: /marketing cookies/i }).click()
    await page.getByRole('button', { name: /save preferences/i }).click()

    const withdrawnCalls = await page.evaluate(() => (window as any).__avenizeFbqCalls as unknown[][])
    const revokeIndex = withdrawnCalls.reduce(
      (last, [command, action], index) => command === 'consent' && action === 'revoke' ? index : last,
      -1,
    )
    const lastTrackIndex = withdrawnCalls.reduce(
      (last, [command], index) => command === 'track' ? index : last,
      -1,
    )
    expect(revokeIndex).toBeGreaterThan(-1)
    expect(lastTrackIndex).toBeLessThan(revokeIndex)
    expect(pixelRequests).toHaveLength(1)

    // A fresh route load with marketing withdrawn must not re-inject the Pixel.
    await page.goto('/pricing')
    await page.waitForTimeout(500)
    expect(pixelRequests).toHaveLength(1)
    const reloadedCalls = await page.evaluate(() => (window as any).__avenizeFbqCalls as unknown[][])
    expect(reloadedCalls.some(([command]) => command === 'track')).toBe(false)
  })
})
