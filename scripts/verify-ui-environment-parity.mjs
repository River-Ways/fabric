#!/usr/bin/env node
/**
 * Read-only evidence for the staging / Cloudflare UI mismatch.
 * Usage: node scripts/verify-ui-environment-parity.mjs
 * Both environments must be publicly reachable from the verifier.
 * Never interpret matching asset names as proof of visual or functional parity.
 */
const environments = [
  { name: 'Cloudflare production', origin: process.env.AVENIZE_PRODUCTION_ORIGIN || 'https://app.avenize.com', path: '/login' },
  { name: 'Vercel staging', origin: process.env.AVENIZE_STAGING_ORIGIN || 'https://fabric-live-git-fix-enable-vercel-deployment-apped2.vercel.app', path: '/login' },
]
const timeoutMs = 15000
const results = []
let failures = 0

function assets(html) {
  const out = { scripts: [], styles: [] }
  for (const match of html.matchAll(/<script\\b[^>]*\\bsrc=["']([^"']+)["']/gi)) out.scripts.push(match[1])
  for (const match of html.matchAll(/<link\\b[^>]*>/gi)) {
    const tag = match[0]
    if (!/\\brel=["']stylesheet["']/i.test(tag)) continue
    const href = tag.match(/\\bhref=["']([^"']+)["']/i)?.[1]
    if (href) out.styles.push(href)
  }
  return { scripts: [...new Set(out.scripts)].sort(), styles: [...new Set(out.styles)].sort() }
}
async function inspect({ name, origin, path }) {
  const url = new URL(path, origin)
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    const response = await fetch(url, { signal: controller.signal, redirect: 'follow', headers: { accept: 'text/html' } })
    const html = await response.text()
    const contentType = response.headers.get('content-type') || ''
    if (!response.ok || !contentType.includes('text/html')) throw new Error(`HTTP ${response.status}, content-type ${contentType || 'missing'}`)
    const manifest = assets(html)
    if (!manifest.scripts.length) throw new Error('HTML did not reference a JavaScript entry bundle')
    const referenced = [...manifest.scripts, ...manifest.styles]
    const checks = await Promise.all(referenced.map(async (asset) => {
      const target = new URL(asset, response.url)
      if (target.origin !== new URL(origin).origin) return { asset, status: 'external (not checked)' }
      const res = await fetch(target, { signal: controller.signal, redirect: 'follow' })
      return { asset, status: res.status, type: res.headers.get('content-type') || '' }
    }))
    if (checks.some(x => typeof x.status === 'number' && x.status !== 200)) throw new Error('At least one referenced CSS/JS asset did not return 200')
    return { name, requestedUrl: url.toString(), servedUrl: response.url, status: response.status, cacheControl: response.headers.get('cache-control'), ...manifest, checks }
  } finally {
    clearTimeout(timer)
  }
}
for (const environment of environments) {
  try {
    results.push(await inspect(environment))
  } catch (error) {
    failures++
    results.push({ name: environment.name, error: error instanceof Error ? error.message : String(error) })
  }
}
const [production, staging] = results
const compare = (key) => JSON.stringify(production[key]) === JSON.stringify(staging[key])
const comparable = !production.error && !staging.error
const sameScripts = comparable && compare('scripts')
const sameStyles = comparable && compare('styles')
if (comparable && (!sameScripts || !sameStyles)) failures++
console.log(JSON.stringify({ results, comparison: {
  comparable, sameScripts: comparable ? sameScripts : null,
  sameStyles: comparable ? sameStyles : null,
  verdict: !comparable ? 'UNVERIFIED: at least one environment could not be inspected'
    : sameScripts && sameStyles ? 'ENTRY ASSETS MATCH: still requires browser visual and journey checks'
    : 'DIFFERENT ENTRY ASSETS: investigate deployed commit, generated bundles and caches',
}}, null, 2))
if (failures) process.exitCode = 1
