#!/usr/bin/env node
/**
 * Live acceptance probe for the Vercel-primary production domains.
 *
 * This is read-only. It never signs in, sends a measurement event, changes
 * DNS, promotes a deployment, or writes to Supabase/payment providers.
 * A real browser is used so Cloudflare's JavaScript Bot Fight Mode challenge
 * can be completed without weakening the site's edge protections.
 */
import { chromium } from '@playwright/test'
import { evaluateProbeResponse } from './lib/live-probe.mjs'
import { cspAllowsOrigin, cspContainsOrigin } from './lib/csp.mjs'

const MARKETING = process.env.ADS_VERCEL_BASE_URL ?? 'https://avenize.com'
const APP = process.env.ADS_VERCEL_APP_URL ?? 'https://app.avenize.com'
const GOOGLE_TAG_ID = 'G-Y3Z19CEEP8'
const checks = []
const externallyBlocked = []
let persistentChallenge = false

function pass(label) { checks.push(`PASS: ${label}`) }
function fail(label, external = false) {
  checks.push(`FAIL: ${label}`)
  if (external) {
    externallyBlocked.push(label)
    persistentChallenge = true
  }
}

function isChallengeState(state) {
  const text = `${state?.title ?? ''}\n${state?.body ?? ''}`.toLowerCase()
  return text.includes('just a moment') || text.includes('checking your browser') ||
    text.includes('performing security verification') || text.includes('verify you are human')
}

async function waitForChallengeResolution(page) {
  try {
    await page.waitForFunction(() => {
      const title = (document.title || '').toLowerCase()
      const body = (document.body?.innerText || '').toLowerCase()
      const challenge = title.includes('just a moment') || body.includes('checking your browser') ||
        body.includes('performing security verification') || body.includes('verify you are human')
      return document.readyState !== 'loading' && !challenge
    }, null, { timeout: 45000 })
  } catch {
    // The caller records a persistent challenge as an external blocker below.
  }
  return await page.evaluate(() => ({
    title: document.title || '',
    body: document.body?.innerText?.slice(0, 3000) || '',
    url: location.href,
  })).catch(() => ({ title: '', body: '', url: '' }))
}

async function navigateAndCapture(page, url) {
  const matchingResponses = []
  const onResponse = (response) => {
    if (response.request().isNavigationRequest() && response.url() === url) matchingResponses.push(response)
  }
  page.on('response', onResponse)
  let navigationError = null
  try {
    await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 })
  } catch (error) {
    navigationError = error instanceof Error ? error.message : 'navigation failed'
  }
  const state = await waitForChallengeResolution(page)
  page.off('response', onResponse)
  const challenge = isChallengeState(state)
  if (challenge) persistentChallenge = true
  return { response: matchingResponses.at(-1) ?? null, navigationError, challenge }
}

async function probe(page, { label, url, method = 'GET', status, headers = {}, bodyIncludes }) {
  if (persistentChallenge) {
    fail(`${label} (not retried after an unresolved Cloudflare challenge)`, true)
    return null
  }
  try {
    let response
    let challenge = false
    if (method === 'HEAD') {
      // HEAD uses the real browser network stack on the app origin, preserving
      // the browser's Cloudflare clearance cookie and user-agent fingerprint.
      const warmup = await navigateAndCapture(page, `${APP}/login`)
      challenge = warmup.challenge
      if (challenge) {
        fail(`${label} (app-host browser challenge did not clear)`, true)
        return null
      }
      const result = await page.evaluate(async (target) => {
        const res = await fetch(target, { method: 'HEAD', redirect: 'manual', credentials: 'include' })
        return { status: res.status, headers: Object.fromEntries(res.headers.entries()) }
      }, url)
      response = new Response(null, { status: result.status, headers: result.headers })
    } else {
      const navigation = await navigateAndCapture(page, url)
      challenge = navigation.challenge
      if (!navigation.response) {
        fail(`${label} (${navigation.navigationError || 'no navigation response'})`, challenge)
        return null
      }
      const body = bodyIncludes ? await navigation.response.text() : null
      response = new Response(body, {
        status: navigation.response.status(),
        headers: navigation.response.headers(),
      })
    }
    const result = await evaluateProbeResponse(response, { status, headers, bodyIncludes })
    if (!result.ok) {
      fail(`${label} (${result.reason})`, result.external || challenge)
      return response
    }
    if (challenge) {
      fail(`${label} (browser challenge did not clear)`, true)
      return response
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

let browser
try {
  browser = await chromium.launch({ headless: true })
  const context = await browser.newContext()
  const page = await context.newPage()

  await probe(page, { label: 'Vercel marketing homepage returns 200 with consent controller and Pixel metadata', url: `${MARKETING}/`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css'] })
  await probe(page, { label: 'Vercel download page returns 200 with consent controls', url: `${MARKETING}/download/`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css', '/download.js', '/download.css'] })
  await probe(page, { label: 'Vercel account deletion page returns 200 with consent controls', url: `${MARKETING}/delete-account.html`, status: 200, bodyIncludes: ['meta-pixel-id', '/marketing-consent.js', '/marketing-consent.css', '/delete-account.css'] })
  await probe(page, {
    label: 'app root redirects to /app',
    url: `${APP}/`,
    status: 307,
    headers: { location: /\/app(?:\?|$)/ },
  })
  const appLogin = await probe(page, {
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
        !scriptSources.some((source) => source === 'https:' || source === 'http:' || source === '*' || source.includes('*')) &&
        !cspContainsOrigin(csp, 'script-src', 'https://www.googletagmanager.com') && !cspContainsOrigin(csp, 'script-src', 'https://static.cloudflareinsights.com') &&
        !scriptSrc.includes("'unsafe-inline'") && !scriptSrc.includes("'unsafe-eval'") &&
        styleSrc && !styleSrc.includes("'unsafe-inline'")) {
      pass('Vercel CSP permits consent-gated Meta Pixel and blocks direct GTM and inline scripts/styles')
    } else {
      fail('Vercel CSP must permit Meta Pixel, exclude direct GTM, and block inline scripts/styles')
    }
  }
  await probe(page, {
    label: 'marketing signup redirects to app host',
    url: `${MARKETING}/signup`,
    status: 308,
    headers: { location: /^https:\/\/app\.avenize\.com\/signup(?:\?|$)/i },
  })
  await probe(page, {
    label: 'unknown marketing route remains a real 404',
    url: `${MARKETING}/avenize-readiness-nonexistent-route-404`,
    status: 404,
  })
  await probe(page, {
    label: 'vendored Tesseract OCR worker is served',
    url: `${APP}/tesseract/worker.min.js`,
    status: 200,
    headers: { 'content-type': /javascript|ecmascript/i },
  })
  await probe(page, {
    label: 'public sitemap is reachable',
    url: `${MARKETING}/sitemap.xml`,
    status: 200,
    headers: { 'content-type': /xml/i },
  })
  await probe(page, {
    label: 'robots.txt declares the sitemap',
    url: `${MARKETING}/robots.txt`,
    status: 200,
    bodyIncludes: 'Sitemap: https://avenize.com/sitemap.xml',
  })
  await probe(page, {
    label: 'metrics path canonicalizes to a trailing slash',
    url: `${APP}/metrics`,
    status: 308,
    headers: { location: /\/metrics\/(?:\?|$)/ },
  })
  await probe(page, {
    label: 'first-party Google Tag Gateway is reachable without sending an event',
    url: `${APP}/metrics/?id=${GOOGLE_TAG_ID}`,
    method: 'HEAD',
    status: 200,
    headers: { 'cache-control': /no-store/i },
  })
} catch (error) {
  fail(`Browser-based production probe could not run (${error instanceof Error ? error.message : 'unknown error'})`)
} finally {
  if (browser) await browser.close().catch(() => {})
}

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nVercel production acceptance: ${checks.length - failures.length}/${checks.length} checks passing.`)
if (externallyBlocked.length) {
  console.log('LIVE BLOCKER: Cloudflare or another external edge policy prevented production verification; this is not a pass.')
  console.log(externallyBlocked.map((item) => `  - ${item}`).join('\n'))
  process.exit(2)
}
if (failures.length) process.exit(1)
