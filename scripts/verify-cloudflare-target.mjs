#!/usr/bin/env node
/**
 * Fail-closed production routing preflight.
 *
 * The repository declares Worker "avenize", but Cloudflare can still route the
 * production hostnames to a different Worker. Never publish to an unattached
 * Worker and report a successful release.
 */
import { readFile } from 'node:fs/promises'

const API = 'https://api.cloudflare.com/client/v4'
const ACCOUNT_ID = (process.env.CLOUDFLARE_ACCOUNT_ID ?? '').trim()
const API_TOKEN = (process.env.CLOUDFLARE_API_TOKEN ?? '').trim()
const ZONE_NAME = 'avenize.com'
const HOSTS = ['avenize.com', 'app.avenize.com']

function stop(message) {
  console.error(`FAIL: ${message}`)
  process.exit(1)
}

async function readJson(path) {
  try {
    const response = await fetch(`${API}${path}`, {
      headers: { Authorization: `Bearer ${API_TOKEN}`, Accept: 'application/json' },
      signal: AbortSignal.timeout(15000),
    })
    const payload = await response.json()
    if (!response.ok || payload.success !== true) {
      const details = (payload.errors ?? []).map((error) => error.message).filter(Boolean).join('; ')
      throw new Error(`Cloudflare API returned HTTP ${response.status}${details ? `: ${details}` : ''}`)
    }
    return payload.result
  } catch (error) {
    stop(error instanceof Error ? error.message : 'Cloudflare API request failed')
  }
}

export async function verifyCloudflareTarget({
  accountId = ACCOUNT_ID,
  apiToken = API_TOKEN,
  fetchImpl = fetch,
  configPath = 'wrangler.jsonc',
} = {}) {
  if (!accountId || !apiToken) {
    throw new Error('CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN are required for production target verification')
  }

  const config = await readFile(configPath, 'utf8')
  const workerName = config.match(/"name":\s*"([^"]+)"/)?.[1]
  if (!workerName) throw new Error('Could not determine the Worker name from wrangler.jsonc')

  const apiGet = async (path) => {
    const response = await fetchImpl(`${API}${path}`, {
      headers: { Authorization: `Bearer ${apiToken}`, Accept: 'application/json' },
      signal: AbortSignal.timeout(15000),
    })
    const payload = await response.json()
    if (!response.ok || payload.success !== true) {
      const details = (payload.errors ?? []).map((error) => error.message).filter(Boolean).join('; ')
      throw new Error(`Cloudflare API returned HTTP ${response.status}${details ? `: ${details}` : ''}`)
    }
    return payload.result
  }

  const zoneResults = await apiGet(`/zones?name=${encodeURIComponent(ZONE_NAME)}`)
  const zone = zoneResults.find((item) => item.name === ZONE_NAME && item.account?.id === accountId)
  if (!zone) throw new Error(`Cloudflare zone ${ZONE_NAME} was not found in the configured account`)

  const [routes, domains] = await Promise.all([
    apiGet(`/zones/${zone.id}/workers/routes`),
    apiGet(`/accounts/${accountId}/workers/domains?zone_name=${encodeURIComponent(ZONE_NAME)}`),
  ])

  const results = HOSTS.map((hostname) => {
    const route = routes.find((item) => item.pattern === `${hostname}/*`)
    const domain = domains.find((item) => item.hostname === hostname && item.service === workerName && item.enabled !== false)
    const routedToTarget = route?.script === workerName
    const attachedToTarget = Boolean(domain)
    const pass = routedToTarget || attachedToTarget
    const actual = route?.script ? `route -> ${route.script}` : domain ? `custom domain -> ${workerName}` : 'no matching route or custom-domain attachment'
    return { hostname, pass, actual }
  })

  const failures = results.filter((item) => !item.pass)
  if (failures.length) {
    const detail = failures.map((item) => `${item.hostname}: ${item.actual}`).join('\n')
    throw new Error(
      `Production routing does not target Worker "${workerName}". No deployment was attempted.\n${detail}\n` +
      'Reconcile the Cloudflare route/custom-domain attachment with wrangler.jsonc before enabling production releases.'
    )
  }

  return { workerName, zone: ZONE_NAME, results }
}

if (process.argv[1] && new URL(import.meta.url).pathname === process.argv[1]) {
  try {
    const result = await verifyCloudflareTarget()
    for (const item of result.results) console.log(`PASS: ${item.hostname} is served by Worker ${result.workerName}`)
    console.log(`Cloudflare production target verified: ${result.workerName} (${result.zone}).`)
  } catch (error) {
    console.error(`FAIL: ${error instanceof Error ? error.message : 'Cloudflare target verification failed'}`)
    process.exitCode = 1
  }
}
