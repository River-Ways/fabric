#!/usr/bin/env node
/**
 * Calibrate Supabase connection details from the DEPLOYED bundle.
 *
 * The publishable key ships in the client bundle by design (RLS is the
 * boundary), so a read-only production probe needs no secret: fetch the live
 * shell, read the hashed JS bundle it references, and extract the project URL
 * and publishable key from it.
 *
 * This exists so production probes are reproducible without a credential and
 * without hard-coding a project reference. It prints shell `export` lines to
 * stdout; nothing is written to disk and no secret is ever logged beyond the
 * publishable values that are already public in the bundle.
 *
 * Usage:
 *   eval "$(node scripts/lib/live-bundle-env.mjs --app-url https://avenize.com)"
 *   python3 scripts/verify_production_contract.py --include-backend
 */
import { PLACEHOLDER, PROJECT_URL, PUBLISHABLE_KEY } from './bundle-env.mjs'

const args = process.argv.slice(2)
const appUrlArg = (() => {
  const i = args.indexOf('--app-url')
  if (i >= 0 && args[i + 1]) return args[i + 1].replace(/\/$/, '')
  return (process.env.APP_URL || '').replace(/\/$/, '')
})()

// The marketing host and the app host are not interchangeable: one may be
// behind a managed challenge or serve a different shell. Try the caller's
// choice first, then the canonical app host, then the marketing host.
const CANDIDATES = [
  appUrlArg,
  'https://app.avenize.com',
  'https://avenize.com',
].filter(Boolean)

const die = (msg) => {
  console.error(`live-bundle-env: ${msg}`)
  process.exit(1)
}

async function get(url) {
  const res = await fetch(url, { redirect: 'follow' })
  if (!res.ok) return null
  return res.text()
}

async function calibrate(appUrl) {
  const shell = await get(`${appUrl}/`)
  if (!shell) return null

  const scripts = [...shell.matchAll(/<script[^>]+src="([^"]+\.js)"/g)].map((m) => m[1])
  // Vite emits the entry as <link rel="modulepreload" href=...>; the inline
  // <script> bootstraps it. Accept both so a shell change does not break this.
  const links = [...shell.matchAll(/<link[^>]+href="([^"]+\/assets\/[^"]+\.js)"/g)].map((m) => m[1])
  const refs = [...new Set([...scripts, ...links])]
  if (refs.length === 0) return null

  const projectUrls = new Set()
  let key = null
  let placeholderRefs = 0

  for (const src of refs) {
    const url = src.startsWith('http') ? src : `${appUrl}${src.startsWith('/') ? '' : '/'}${src}`
    const code = await get(url)
    if (!code) continue
    for (const m of code.match(PROJECT_URL) ?? []) projectUrls.add(m)
    if (!key) key = code.match(PUBLISHABLE_KEY)?.[0] ?? null
    placeholderRefs += code.split(PLACEHOLDER).length - 1
  }

  if (projectUrls.size === 0 || !key) return null
  return { appUrl, refs, projectUrls: [...projectUrls], key, placeholderRefs }
}

let result = null
for (const candidate of CANDIDATES) {
  result = await calibrate(candidate)
  if (result) break
}
if (!result) die(`could not calibrate from any of: ${CANDIDATES.join(', ')}`)

const { appUrl, refs, projectUrls, key, placeholderRefs } = result

// One project URL is expected; more means the bundle is misconfigured.
const [url] = projectUrls
if (projectUrls.size > 1) {
  console.error(`live-bundle-env: WARNING ${projectUrls.size} project URLs in bundle: ${projectUrls.join(', ')}`)
}

console.log(`# calibrated from ${appUrl} (${refs.length} bundle file(s))`)
console.log(`# placeholder refs in bundle: ${placeholderRefs}`)
console.log(`export SUPABASE_URL='${url}'`)
console.log(`export SUPABASE_ANON_KEY='${key}'`)
console.log(`export VITE_SUPABASE_URL='${url}'`)
console.log(`export VITE_SUPABASE_ANON_KEY='${key}'`)

