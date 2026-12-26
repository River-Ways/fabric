import { chromium } from '@playwright/test'

/**
 * Run production probes in an ordinary browser context. Cloudflare Bot Fight
 * Mode remains enabled and gets to execute its normal browser challenge.
 */
export async function withProductionBrowser(callback) {
  const browser = await chromium.launch({ headless: true })
  try {
    const context = await browser.newContext()
    const page = await context.newPage()
    page.setDefaultNavigationTimeout(60000)
    return await callback(page)
  } finally {
    await browser.close()
  }
}

/**
 * Navigate through Cloudflare's normal challenge flow and retain every
 * top-level document response. Challenge responses are excluded from
 * firstNonChallenge so the caller can inspect the actual origin response after
 * a successful browser challenge. Redirect responses remain visible.
 */
export async function navigateProductionPage(page, url) {
  const responses = []
  const onResponse = (response) => {
    const request = response.request()
    if (request.isNavigationRequest() && request.frame() === page.mainFrame()) {
      responses.push(response)
    }
  }

  page.on('response', onResponse)
  let initialResponse = null
  let navigationError = null

  try {
    initialResponse = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 })
  } catch (error) {
    navigationError = error instanceof Error ? error.message : String(error)
  }

  await page.waitForLoadState('networkidle', { timeout: 10000 }).catch(() => {})
  await page.waitForTimeout(8000)
  page.off('response', onResponse)

  if (responses.length === 0 && initialResponse) responses.push(initialResponse)

  const targetUrl = new URL(url)
  const matchesTarget = (response) => {
    const observedUrl = new URL(response.url())
    return observedUrl.origin === targetUrl.origin && observedUrl.pathname === targetUrl.pathname
  }
  const targetResponses = responses.filter(matchesTarget)
  const firstNonChallenge = targetResponses.find((response) =>
    response.headers()['cf-mitigated']?.toLowerCase() !== 'challenge'
  ) ?? null

  return {
    requestedUrl: url,
    responses,
    firstNonChallenge,
    finalResponse: targetResponses.at(-1) ?? initialResponse,
    navigationError,
  }
}

/**
 * Convert browser response headers to the Fetch API Headers type. Chromium
 * can expose malformed optional edge headers; omit those values rather than
 * letting one unrelated header abort checks of the required security headers.
 */
export function safeResponseHeaders(response) {
  const headers = new Headers()
  for (const [name, value] of Object.entries(response.headers())) {
    if (typeof value !== 'string' || /[\\r\\n]/.test(value)) continue
    try {
      headers.set(name, value)
    } catch {
      // Invalid optional edge header: required headers are still checked below.
    }
  }
  return headers
}
