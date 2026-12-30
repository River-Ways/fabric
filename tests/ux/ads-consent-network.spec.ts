import { expect, test } from '@playwright/test'

test.describe('Meta Pixel consent network boundary', () => {
  test('loads only after marketing opt-in and revokes after withdrawal', async ({ page, browserName }) => {
    test.skip(browserName !== 'chromium', 'The deterministic script stub is exercised in Chromium only.')

    const pixelRequests: string[] = []
    const pixelEventRequests: string[] = []
    const gtmResponses: number[] = []
    page.on('response', (response) => {
      if (response.url().includes('googletagmanager.com/gtm.js')) gtmResponses.push(response.status())
    })

    await page.route('https://connect.facebook.net/**', async (route) => {
      const url = route.request().url()
      if (!url.includes('/fbevents.js')) {
        await route.abort()
        return
      }
      pixelRequests.push(url)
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
    // Let the real public GTM container load, but block outbound analytics/ad
    // beacons so this test never sends test events to Google or Meta.
    await page.route('https://www.facebook.com/tr/**', async (route) => {
      pixelEventRequests.push(route.request().url())
      await route.abort()
    })
    for (const pattern of [
      'https://www.google-analytics.com/**',
      'https://analytics.google.com/**',
      'https://www.googleadservices.com/**',
      'https://googleads.g.doubleclick.net/**',
      'https://stats.g.doubleclick.net/**',
    ]) {
      await page.route(pattern, (route) => route.abort())
    }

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
    await expect.poll(() => gtmResponses.length).toBeGreaterThan(0)
    expect(gtmResponses[0]).toBe(200)
    await page.waitForTimeout(400)
    expect(pixelRequests).toHaveLength(0)
    expect(pixelEventRequests).toHaveLength(0)

    // Marketing opt-in is the only action that may request fbevents.js.
    await page.evaluate(() => window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences')))
    await page.getByRole('switch', { name: /marketing cookies/i }).click()
    await page.getByRole('button', { name: /save preferences/i }).click()
    await expect.poll(() => pixelRequests.length).toBeGreaterThan(0)
    const pixelScriptCountAfterGrant = pixelRequests.length

    await expect.poll(async () => {
      const calls = await page.evaluate(() => (window as any).__avenizeFbqCalls as unknown[][])
      return calls.some(([command, event]) => command === 'track' && event === 'PageView')
    }).toBe(true)

    // Withdrawal must place revoke after the last track call and stop further beacons.
    const pixelEventCountAfterGrant = pixelEventRequests.length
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
    expect(pixelEventRequests).toHaveLength(pixelEventCountAfterGrant)

    // A fresh route load with marketing withdrawn must not re-inject the Pixel.
    await page.goto('/pricing')
    await page.waitForTimeout(500)
    expect(pixelRequests.length).toBe(pixelScriptCountAfterGrant)
    expect(pixelEventRequests).toHaveLength(pixelEventCountAfterGrant)
    const reloadedCalls = await page.evaluate(() => (window as any).__avenizeFbqCalls as unknown[][])
    expect(reloadedCalls.some(([command]) => command === 'track')).toBe(false)
  })
})
