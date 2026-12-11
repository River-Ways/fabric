import { chromium } from '@playwright/test'
import { classifyProductionResponse, REQUIRED_PRODUCTION_HEADERS } from './production-probe-classification.mjs'

const targets = [
  { url: 'https://avenize.com/', label: 'Marketing homepage', expectedStatus: 200 },
  { url: 'https://avenize.com/security', label: 'Public security page', expectedStatus: 200 },
  { url: 'https://app.avenize.com/login', label: 'App login route', expectedStatus: 200, robots: 'noindex' },
  { url: 'https://avenize.com/robots.txt', label: 'Public robots.txt', expectedStatus: 200, bodyIncludes: ['Disallow: /app', 'Sitemap: https://avenize.com/sitemap.xml'] },
  { url: 'https://avenize.com/sitemap.xml', label: 'Public sitemap', expectedStatus: 200, bodyIncludes: ['https://avenize.com/pricing'] },
]

const failures = []
const passes = []
let browser

try {
  browser = await chromium.launch({ headless: true })
  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    ignoreHTTPSErrors: false,
  })
  const page = await context.newPage()
  page.setDefaultNavigationTimeout(60000)

  for (const target of targets) {
    try {
      // Start observing a successful navigation before goto. If Cloudflare
      // presents a solvable Managed Challenge first, Chromium must complete it
      // and reload the target before this probe can pass.
      const challengeResolution = page.waitForResponse(
        (candidate) => candidate.url() === target.url && candidate.status() >= 200 && candidate.status() < 400,
        { timeout: 20000 },
      ).catch(() => null)
      let response = await page.goto(target.url, { waitUntil: 'domcontentloaded' })
      if (!response) {
        failures.push(`${target.label}: browser navigation returned no HTTP response`)
        continue
      }
      if (response.status() === 403 && response.headers()['cf-mitigated'] === 'challenge') {
        const resolved = await challengeResolution
        if (!resolved) {
          failures.push(`${target.label}: Chromium could not complete Cloudflare Managed Challenge`)
          continue
        }
        response = resolved
        await page.waitForLoadState('domcontentloaded').catch(() => undefined)
      }

      const status = response.status()
      const headers = new Headers(await response.allHeaders())
      const result = classifyProductionResponse({
        url: target.url,
        status,
        headers,
        requiredHeaders: REQUIRED_PRODUCTION_HEADERS,
      })

      if (result.state !== 'pass') {
        failures.push(`${target.label}: ${result.reason || `HTTP ${status}`}`)
        continue
      }
      if (target.expectedStatus && status !== target.expectedStatus) {
        failures.push(`${target.label}: expected HTTP ${target.expectedStatus}, received ${status}`)
        continue
      }
      if (target.finalPath && new URL(page.url()).pathname !== target.finalPath) {
        failures.push(`${target.label}: expected final path ${target.finalPath}, received ${new URL(page.url()).pathname}`)
        continue
      }
      if (target.robots && !/noindex/i.test(headers.get('x-robots-tag') || '')) {
        failures.push(`${target.label}: X-Robots-Tag must contain noindex`)
        continue
      }
      if (target.bodyIncludes) {
        const body = await response.text()
        const missing = target.bodyIncludes.filter((value) => !body.includes(value))
        if (missing.length) {
          failures.push(`${target.label}: served response is missing: ${missing.join(', ')}`)
          continue
        }
      }

      passes.push(`${target.label}: HTTP ${status}; required security headers present`)
    } catch (error) {
      failures.push(`${target.label}: ${error instanceof Error ? error.message : String(error)}`)
    }
  }
} catch (error) {
  failures.push(`Chromium could not start: ${error instanceof Error ? error.message : String(error)}`)
} finally {
  await browser?.close()
}

for (const result of passes) console.log(`PASS: ${result}`)
for (const result of failures) console.error(`FAIL: ${result}`)
console.log(`\nBrowser production security verification: ${passes.length}/${targets.length} passed; ${failures.length} failed.`)

if (failures.length) {
  console.error('Production security remains unverified. Browser challenge responses and missing security headers are not treated as passes.')
  process.exitCode = 1
} else {
  console.log('Production security probe PASS: browser-observed responses include required headers and public crawl surfaces are available.')
}
