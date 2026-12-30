import { classifyProductionResponse, REQUIRED_PRODUCTION_HEADERS } from './production-probe-classification.mjs'
import { probeCloudflareWithBrowser, closeCloudflareBrowserProbe } from './cloudflare-browser-probe.mjs'

const targets = [
  'https://avenize.com/',
  'https://avenize.com/security',
  'https://app.avenize.com/app',
]
const failures = []
const blocked = []

for (const url of targets) {
  try {
    // Keep redirects visible. A redirect is not a verified final response until
    // the destination is checked too; this probe does not silently follow it.
    const res = await fetch(url, { redirect: 'manual' })
    let result = classifyProductionResponse({
      url,
      status: res.status,
      headers: res.headers,
      requiredHeaders: REQUIRED_PRODUCTION_HEADERS,
    })

    if (result.state === 'blocked') {
      // Retry a Managed Challenge in a normal browser. If it still cannot
      // pass, keep the result blocked; never downgrade the protection.
      try {
        const browserResult = await probeCloudflareWithBrowser(url)
        if (browserResult) {
          result = classifyProductionResponse({
            url,
            status: browserResult.status,
            headers: browserResult.headers,
            requiredHeaders: REQUIRED_PRODUCTION_HEADERS,
          })
        }
      } catch {
        // Preserve the original external blocker when browser verification
        // cannot run in the current environment.
      }
    }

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
      reason: 'Request could not be completed; production security remains unverified: ' +
        (error instanceof Error ? error.message : String(error)),
    })
  }
}

await closeCloudflareBrowserProbe()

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
  console.log('Production security probe PASS: all target responses were observed and required headers were present.')
}
