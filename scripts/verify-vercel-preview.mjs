#!/usr/bin/env node
/**
 * Live Vercel Preview acceptance probe.
 *
 * Run only against a Vercel Preview URL for the exact candidate SHA:
 *   VERCEL_PREVIEW_URL=https://<deployment>.vercel.app npm run verify:vercel-preview
 *
 * If Deployment Protection is enabled, provide VERCEL_AUTOMATION_BYPASS_SECRET
 * through the environment. The secret is never printed or written to reports.
 */
const base = (process.env.VERCEL_PREVIEW_URL ?? '').trim().replace(/\/$/, '')
const bypassSecret = process.env.VERCEL_AUTOMATION_BYPASS_SECRET ?? ''
const checks = []
let blocked = false

function pass(label) { checks.push({ status: 'PASS', label }) }
function fail(label) { checks.push({ status: 'FAIL', label }) }
function block(label) { checks.push({ status: 'BLOCKED', label }); blocked = true }

if (!base) {
  block('VERCEL_PREVIEW_URL is required; no Preview URL was supplied.')
} else {
  let parsed
  try { parsed = new URL(base) } catch { parsed = null }
  if (!parsed || parsed.protocol !== 'https:') {
    fail('VERCEL_PREVIEW_URL must be an HTTPS URL.')
  } else {
    const headers = bypassSecret ? { 'x-vercel-protection-bypass': bypassSecret } : {}
    async function request(path, redirect = 'follow') {
      try {
        return await fetch(new URL(path, base), { headers, redirect, signal: AbortSignal.timeout(15000) })
      } catch (error) {
        return { status: 0, headers: new Headers(), text: async () => '', error }
      }
    }
    async function html(path, label, predicate) {
      const response = await request(path)
      if ([401, 403].includes(response.status) || response.status === 302 && (response.headers.get('location') ?? '').includes('vercel.com')) {
        block(`${label}: Preview is protected; provide VERCEL_AUTOMATION_BYPASS_SECRET without exposing it in logs.`)
        return null
      }
      if (response.status === 0) {
        fail(`${label}: request failed (${response.error?.message ?? 'network error'}).`)
        return null
      }
      const body = await response.text()
      if (response.status !== 200) {
        fail(`${label}: expected HTTP 200, received ${response.status}.`)
        return null
      }
      if (!predicate(body)) {
        fail(`${label}: response body did not match the expected page type.`)
        return null
      }
      pass(label)
      return { response, body }
    }

    const home = await html('/', 'Preview root serves the static marketing homepage', (body) =>
      /<h1\b/i.test(body) && /avenize\.com\//i.test(body) && !/id=["']root["']/i.test(body))
    if (home) {
      const csp = home.response.headers.get('content-security-policy') ?? ''
      if (csp.includes('https://connect.facebook.net')) pass('Preview CSP allows Meta Pixel script')
      else fail('Preview CSP blocks or omits connect.facebook.net.')
      for (const [header, label] of [
        ['strict-transport-security', 'Preview HSTS header'],
        ['x-content-type-options', 'Preview nosniff header'],
        ['x-frame-options', 'Preview frame-denial header'],
        ['referrer-policy', 'Preview referrer policy'],
        ['permissions-policy', 'Preview permissions policy'],
      ]) {
        if (home.response.headers.get(header)) pass(label)
        else fail(`${label} is missing.`)
      }
      if ((home.response.headers.get('x-robots-tag') ?? '').toLowerCase().includes('noindex')) pass('Preview host is noindex')
      else fail('Preview host is missing X-Robots-Tag: noindex.')
    }

    if (!blocked) {
      await html('/pricing', 'Preview pricing page renders as public marketing content', (body) =>
        /<h1\b/i.test(body) && /pricing/i.test(body))
    const app = await html('/app', 'Preview /app resolves to the SPA shell', (body) =>
      /id=["']root["']/i.test(body))
    await html('/login', 'Preview /login resolves to the SPA shell', (body) =>
      /id=["']root["']/i.test(body))

    if (app) {
      const cache = (app.response.headers.get('cache-control') ?? '').toLowerCase()
      if (cache.includes('no-store') && cache.includes('private')) pass('Preview application route is private and non-cacheable')
      else fail('Preview application route must be private, no-cache and no-store.')
      const asset = app.body.match(/(?:src|href)=["']([^"']*\/assets\/[^"']+)["']/i)?.[1]
      if (asset) {
        const assetResponse = await request(asset)
        const assetCache = (assetResponse.headers.get('cache-control') ?? '').toLowerCase()
        if (assetResponse.status === 200 && assetCache.includes('immutable')) pass('Content-hashed application assets are immutable')
        else fail('Content-hashed application assets must return HTTP 200 with immutable caching.')
      } else {
        fail('SPA shell did not reference a content-hashed /assets/ bundle.')
      }
    }

    const book = await request('/book', 'manual')
    if ([307, 308].includes(book.status) && (book.headers.get('location') ?? '').endsWith('/contact')) pass('Generic /book redirects to /contact')
    else fail(`Generic /book redirect expected 307/308 to /contact; received ${book.status}.`)

    const payment = await request('/?reference=avenize-preview-probe', 'manual')
    const paymentLocation = payment.headers.get('location') ?? ''
    if ([307, 308].includes(payment.status) && paymentLocation.includes('/app/subscription') && paymentLocation.includes('reference=avenize-preview-probe')) {
      pass('Payment-return query is forwarded to authenticated Subscription & Billing')
    } else {
      fail('Payment-return query did not redirect to Subscription & Billing with its opaque reference.')
    }

    for (const path of ['/answers/avenize-preview-missing-page', '/resources/avenize-preview-missing-page', '/avenize-preview-missing-page']) {
      const response = await request(path)
      if (response.status === 404) pass(`Unknown marketing path returns 404: ${path}`)
      else fail(`Unknown marketing path must return HTTP 404: ${path} returned ${response.status}.`)
    }
    }
  }
}

const failed = checks.filter((item) => item.status === 'FAIL')
const blockedChecks = checks.filter((item) => item.status === 'BLOCKED')
console.log(JSON.stringify({
  gate: 'AVENIZE_VERCEL_PREVIEW_ACCEPTANCE',
  decision: failed.length ? 'FAIL' : blockedChecks.length ? 'BLOCKED' : 'PASS',
  checks,
  summary: {
    passed: checks.filter((item) => item.status === 'PASS').length,
    failed: failed.length,
    blocked: blockedChecks.length,
  },
}, null, 2))
process.exitCode = failed.length ? 1 : blocked ? 2 : 0
