import { withProductionBrowser, navigateProductionPage, safeResponseHeaders } from './production-browser-session.mjs'
import { classifyProductionResponse, REQUIRED_PRODUCTION_HEADERS } from './production-probe-classification.mjs'

const targets = [
  'https://avenize.com/',
  'https://avenize.com/security',
  'https://app.avenize.com/app',
]
const failures = []
const blocked = []

try {
  await withProductionBrowser(async (page) => {
    for (const url of targets) {
      const navigation = await navigateProductionPage(page, url)
      const response = navigation.finalResponse

      if (!response) {
        blocked.push({
          state: 'blocked',
          url,
          reason: navigation.navigationError || 'Browser navigation completed without an observable document response.',
        })
        continue
      }

      const finalUrl = new URL(response.url())
      const targetUrl = new URL(url)
      if (finalUrl.origin !== targetUrl.origin || finalUrl.pathname !== targetUrl.pathname) {
        blocked.push({
          state: 'blocked',
          url,
          finalUrl: response.url(),
          reason: 'Browser navigation ended at a different URL; redirect destination was not independently requested.',
        })
        continue
      }

      const result = classifyProductionResponse({
        url: response.url(),
        status: response.status(),
        headers: safeResponseHeaders(response),
        requiredHeaders: REQUIRED_PRODUCTION_HEADERS,
      })

      if (result.state === 'blocked') {
        blocked.push(result)
        console.warn(JSON.stringify(result))
      } else if (result.state === 'fail') {
        failures.push(result)
        console.error(JSON.stringify(result))
      } else {
        console.log(JSON.stringify(result))
      }
    }
  })
} catch (error) {
  blocked.push({
    state: 'blocked',
    reason: 'Chromium could not complete the production probe; security remains unverified: ' +
      (error instanceof Error ? error.message : String(error)),
  })
}

if (failures.length || blocked.length) {
  if (failures.length) console.error(JSON.stringify({ state: 'fail', failures }))
  if (blocked.length) console.error(JSON.stringify({
    state: 'blocked',
    reason: 'Production security could not be fully verified; blocked checks are not passes.',
    blocked,
  }))
  process.exitCode = failures.length ? 1 : 2
} else {
  console.log('Production security probe PASS: Chromium observed all target responses and required headers.')
}
