import { chromium } from '@playwright/test'
import { classifyProductionResponse, REQUIRED_PRODUCTION_HEADERS } from './production-probe-classification.mjs'

const targets = [
  'https://avenize.com/',
  'https://avenize.com/security',
  'https://app.avenize.com/app',
]
const failures = []
const blocked = []

let browser
try {
  // Use a real Chromium session so Cloudflare Bot Fight Mode can run its normal
  // browser challenge. This is not a WAF bypass: no challenge is disabled,
  // skipped, or solved through a service token.
  browser = await chromium.launch({ headless: true })
  const context = await browser.newContext()
  const page = await context.newPage()
  page.setDefaultNavigationTimeout(60000)

  for (const url of targets) {
    const navigationResponses = []
    const onResponse = (response) => {
      const request = response.request()
      if (request.isNavigationRequest() && request.frame() === page.mainFrame()) {
        navigationResponses.push(response)
      }
    }
    page.on('response', onResponse)

    try {
      const initialResponse = await page.goto(url, { waitUntil: 'domcontentloaded' })
      // Bot Fight Mode may issue a browser challenge and then reload the
      // requested document. Observe the final main-frame response, not only
      // the initial challenge response.
      await page.waitForLoadState('networkidle', { timeout: 10000 }).catch(() => {})
      await page.waitForTimeout(8000)

      const finalResponse = navigationResponses.at(-1) ?? initialResponse
      if (!finalResponse) {
        blocked.push({
          state: 'blocked',
          url,
          reason: 'Browser navigation completed without an observable document response.',
        })
        continue
      }

      const finalUrl = new URL(finalResponse.url())
      const targetUrl = new URL(url)
      if (finalUrl.origin !== targetUrl.origin || finalUrl.pathname !== targetUrl.pathname) {
        blocked.push({
          state: 'blocked',
          url,
          finalUrl: finalResponse.url(),
          reason: 'Browser navigation ended at a different URL; redirect destination was not independently requested.',
        })
        continue
      }

      const result = classifyProductionResponse({
        url: finalResponse.url(),
        status: finalResponse.status(),
        headers: new Headers(finalResponse.headers()),
        requiredHeaders: REQUIRED_PRODUCTION_HEADERS,
      })

      if (result.state === 'blocked') {
        blocked.push(result)
        console.warn(JSON.stringify(result))
        continue
      }
      if (result.state === 'fail') {
        failures.push(result)
        console.error(JSON.stringify(result))
        continue
      }
      console.log(JSON.stringify(result))
    } catch (error) {
      blocked.push({
        state: 'blocked',
        url,
        reason: 'Browser request could not be completed; production security remains unverified: ' +
          (error instanceof Error ? error.message : String(error)),
      })
    } finally {
      page.off('response', onResponse)
    }
  }
} catch (error) {
  blocked.push({
    state: 'blocked',
    reason: 'Chromium could not be started; production security remains unverified: ' +
      (error instanceof Error ? error.message : String(error)),
  })
} finally {
  await browser?.close()
}

if (failures.length || blocked.length) {
  if (failures.length) {
    console.error(JSON.stringify({ state: 'fail', failures }))
  }
  if (blocked.length) {
    console.error(JSON.stringify({
      state: 'blocked',
      reason: 'Production security could not be fully verified; blocked checks are not passes.',
      blocked,
    }))
  }
  process.exitCode = failures.length ? 1 : 2
} else {
  console.log('Production security probe PASS: all target responses were observed in Chromium and required headers were present.')
}
