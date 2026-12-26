let browserSession = null

/**
 * Resolve Cloudflare Managed Challenge through a normal JavaScript-capable
 * browser. This does not disable Bot Fight Mode, forge clearance cookies, or
 * bypass challenge checks; it lets the browser execute Cloudflare's challenge.
 */
export async function probeCloudflareWithBrowser(url, { includeBody = false, waitMs = 8_000 } = {}) {
  if (!browserSession) {
    const { chromium } = await import('@playwright/test')
    const browser = await chromium.launch({ headless: true })
    const context = await browser.newContext()
    const page = await context.newPage()
    page.setDefaultNavigationTimeout(45_000)
    browserSession = { browser, page }
  }

  const expected = new URL(url)
  const responses = []
  const onResponse = (response) => {
    try {
      const actual = new URL(response.url())
      if (actual.origin === expected.origin && actual.pathname === expected.pathname) responses.push(response)
    } catch {
      // Ignore non-HTTP responses.
    }
  }

  const { page } = browserSession
  page.on('response', onResponse)
  try {
    await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 45_000 })
  } catch {
    // The initial navigation may receive a challenge before its JS completes.
  }
  await page.waitForTimeout(waitMs)
  page.off('response', onResponse)

  const response = responses.at(-1)
  if (!response) return null
  return {
    status: response.status(),
    headers: new Headers(await response.allHeaders()),
    body: includeBody ? await response.text().catch(() => '') : '',
  }
}

export async function closeCloudflareBrowserProbe() {
  if (!browserSession) return
  await browserSession.browser.close().catch(() => {})
  browserSession = null
}
