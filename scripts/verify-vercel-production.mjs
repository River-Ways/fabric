#!/usr/bin/env node
/**
 * Live acceptance probe for the Vercel-primary production domains.
 *
 * This is read-only. It never signs in, sends a measurement event, changes
 * DNS, promotes a deployment, or writes to Supabase/payment providers.
 */
import { cspAllowsOrigin, cspContainsOrigin } from './lib/csp.mjs'

const MARKETING = process.env.ADS_VERCEL_BASE_URL ?? 'https://avenize.com'
const APP = process.env.ADS_VERCEL_APP_URL ?? 'https://app.avenize.com'
const GOOGLE_TAG_ID = 'G-Y3Z19CEEP8'
const checks = []
const externallyBlocked = []

function pass(label) { checks.push(`PASS: ${label}`) }
function fail(label, external = false) {
  checks.push(`FAIL: ${label}`)
  if (external) externallyBlocked.push(label)
}

async function probe({ label, url, method = 'GET', status, headers = {}, bodyIncludes }) {
  try {
    const response = await fetch(url, { method, redirect: 'manual', headers: { 'User-Agent': 'Avenize-Readiness-Probe/1.0' } })
    const challenge = response.headers.get('cf-mitigated') === 'challenge'
    if (response.status !== status) {
      fail(`${label} (expected HTTP ${status}, received ${response.status})`, challenge)
      return null
    }
    for (const [name, expected] of Object.entries(headers)) {
      const actual = response.headers.get(name)
      if (!actual || !expected.test(actual)) {
        fail(`${label} (header ${name} missing or incorrect)`, challenge)
        return response
      }
    }
    if (bodyIncludes) {
      const body = await response.text()
      const required = Array.isArray(bodyIncludes) ? bodyIncludes : [bodyIncludes]
      if (required.some((value) => !body.includes(value))) {
        fail(`${label} (served content did not contain the expected directive)`, challenge)
        return response
      }
    }
    pass(label)
    return response
  } catch (error) {
    fail(`${label} (${error instanceof Error ? error.message : 'request failed'})`)
    return null
  }
}

if (process.env.VERIFY_VERCEL_LIVE !== '1') {
  console.error('Set VERIFY_VERCEL_LIVE=1 to run the read-only Vercel production probe.')
  process.exit(2)
}

await probe({ label: 'Vercel marketing homepage returns 200 with consent controller and Pixel metadata', url: `${MARKETING}/`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css'] })
await probe({ label: 'Vercel download page returns 200 with consent controls', url: `${MARKETING}/download/`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css', '/download.js', '/download.css'] })
await probe({ label: 'Vercel account deletion page returns 200 with consent controls', url: `${MARKETING}/delete-account.html`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css', '/delete-account.css'] })
await probe({
  label: 'app root redirects to /app',
  url: `${APP}/`,
  status: 307,
  headers: { location: /\/app(?:\?|$)/ },
})
const appLogin = await probe({
  label: 'app login is reachable and private',
  url: `${APP}/login`,
  status: 200,
  headers: {
    'x-robots-tag': /noindex/i,
    'cache-control': /no-store/i,
    'strict-transport-security': /max-age=63072000/i,
    'x-content-type-options': /nosniff/i,
    'x-frame-options': /DENY/i,
  },
})
if (appLogin) {
  const csp = appLogin.headers.get('content-security-policy') ?? ''
  const scriptSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src ')) ?? ''
  const styleSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('style-src ')) ?? ''
  const scriptSources = scriptSrc.split(/\s+/).slice(1)
  if (cspAllowsOrigin(csp, 'script-src', 'https://connect.facebook.net') &&
      !scriptSources.some((source) => source === 'https:' || source === 'http:' || source === 'data:' || source === 'blob:' || source === '*' || source.includes('*')) &&
      !cspContainsOrigin(csp, 'script-src', 'https://www.googletagmanager.com') && !cspContainsOrigin(csp, 'script-src', 'https://static.cloudflareinsights.com') &&
      !scriptSrc.includes("'unsafe-inline'") && !scriptSrc.includes("'unsafe-eval'") &&
      styleSrc && !styleSrc.includes("'unsafe-inline'")) {
    pass('Vercel CSP permits consent-gated Meta Pixel and blocks direct GTM and inline scripts/styles')
  } else {
    fail('Vercel CSP must permit Meta Pixel, exclude direct GTM, and block inline scripts/styles')
  }
}
await probe({
  label: 'marketing signup redirects to app host',
  url: `${MARKETING}/signup`,
  status: 308,
  headers: { location: /^https:\/\/app\.avenize\.com\/signup(?:\?|$)/i },
})
await probe({
  label: 'unknown marketing route remains a real 404',
  url: `${MARKETING}/avenize-readiness-nonexistent-route-404`,
  status: 404,
})
await probe({
  label: 'vendored Tesseract OCR worker is served',
  url: `${APP}/tesseract/worker.min.js`,
  status: 200,
  headers: { 'content-type': /javascript|ecmascript/i },
})
await probe({
  label: 'public sitemap is reachable',
  url: `${MARKETING}/sitemap.xml`,
  status: 200,
  headers: { 'content-type': /xml/i },
})
await probe({
  label: 'robots.txt declares the sitemap',
  url: `${MARKETING}/robots.txt`,
  status: 200,
  bodyIncludes: 'Sitemap: https://avenize.com/sitemap.xml',
})
await probe({
  label: 'metrics path canonicalizes to a trailing slash',
  url: `${APP}/metrics`,
  status: 308,
  headers: { location: /\/metrics\/(?:\?|$)/ },
})
await probe({
  label: 'first-party Google Tag Gateway is reachable without sending an event',
  url: `${APP}/metrics/?id=${GOOGLE_TAG_ID}`,
  method: 'HEAD',
  status: 200,
  headers: { 'cache-control': /no-store/i },
})

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nVercel production acceptance: ${checks.length - failures.length}/${checks.length} checks passing.`)
if (externallyBlocked.length) {
  console.log('LIVE BLOCKER: Cloudflare or another external edge policy prevented production verification; this is not a pass.')
  console.log(externallyBlocked.map((item) => `  - ${item}`).join('\n'))
  process.exit(2)
}
if (failures.length) process.exit(1)
