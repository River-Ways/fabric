#!/usr/bin/env node
/**
 * Production analytics verification (Phase 2/3).
 *
 * Answers, from a real browser against the real deployment, whether GA4
 * collects anything and where the chain breaks. Every verdict is derived from
 * an observed network request or an evaluated page value — never from grepping
 * the repository.
 *
 * Usage: node scripts/verify-analytics-production.mjs [baseUrl]
 */
import { chromium } from 'playwright'

const BASE = process.argv[2] || 'https://fabric-eta.vercel.app'
const MEASUREMENT_ID = 'G-Y3Z19CEEP8'

const gtagRequests = []
const collectRequests = []
const pageResponses = []

function isGtag(url) {
  return /googletagmanager\.com/.test(url)
}
function isCollect(url) {
  return /google-analytics\.com|\/g\/collect|\/collect/.test(url)
}

const browser = await chromium.launch({
  headless: true,
  args: ['--disable-blink-features=AutomationControlled'],
})
const context = await browser.newContext({
  viewport: { width: 1366, height: 900 },
  userAgent:
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36',
})
const page = await context.newPage()

page.on('request', (req) => {
  const url = req.url()
  if (isGtag(url)) gtagRequests.push({ url, method: req.method() })
  if (isCollect(url)) collectRequests.push({ url, method: req.method(), phase: 'request' })
})
page.on('response', (res) => {
  const url = res.url()
  if (isGtag(url) || isCollect(url)) {
    pageResponses.push({ url, status: res.status() })
  }
})
page.on('console', (msg) => {
  if (/gtag|analytics|consent|csp|content security/i.test(msg.text())) {
    console.log(`  [console:${msg.type()}] ${msg.text().slice(0, 200)}`)
  }
})
page.on('requestfailed', (req) => {
  if (isGtag(req.url()) || isCollect(req.url())) {
    console.log(`  [requestfailed] ${req.url().slice(0, 120)} :: ${req.failure()?.errorText}`)
  }
})

console.log(`\n=== PRODUCTION ANALYTICS VERIFICATION ===`)
console.log(`target      : ${BASE}`)
console.log(`expected id : ${MEASUREMENT_ID}`)
console.log(`started     : ${new Date().toISOString()}\n`)

const resp = await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 60000 })
console.log(`[1] page load        : HTTP ${resp?.status()}  title="${(await page.title()).slice(0, 60)}"`)

// Wait for the async gtag.js tag to settle.
await page.waitForTimeout(6000)

// --- script tag presence + gtag() existence ------------------------------
const boot = await page.evaluate((mid) => {
  const tags = Array.from(document.querySelectorAll('script[src]')).map((s) => s.src)
  return {
    gtagScriptTags: tags.filter((s) => s.includes('googletagmanager.com')),
    hasMeasurementIdInHtml: document.documentElement.innerHTML.includes(mid),
    gtagFn: typeof window.gtag,
    dataLayerLen: Array.isArray(window.dataLayer) ? window.dataLayer.length : null,
  }
}, MEASUREMENT_ID)

console.log(`[2] gtag.js script   : ${boot.gtagScriptTags.length} tag(s) in DOM`)
boot.gtagScriptTags.forEach((s) => console.log(`      ${s}`))
console.log(`[3] measurement id   : ${boot.hasMeasurementIdInHtml ? 'present in DOM' : 'NOT FOUND in DOM'}`)
console.log(`[4] window.gtag()    : ${boot.gtagFn}`)
console.log(`[5] dataLayer length : ${boot.dataLayerLen}`)

// --- consent banner + default consent state ------------------------------
const banner = await page.evaluate(() => {
  const btn = Array.from(document.querySelectorAll('button')).find((b) =>
    /accept all/i.test(b.textContent || ''),
  )
  return { present: Boolean(btn), label: btn?.textContent?.trim() || null }
})
console.log(`[6] consent banner   : ${banner.present ? `present ("${banner.label}")` : 'NOT PRESENT'}`)

const consentDefault = await page.evaluate(() => {
  const dl = Array.isArray(window.dataLayer) ? window.dataLayer : []
  const entries = dl.filter((e) => e && e[0] === 'consent')
  return entries.map((e) => {
    const payload = {}
    for (const item of Array.from(e[2] || [])) {
      // gtag arguments objects are array-like
    }
    return { command: e[1], raw: JSON.stringify(e[2]) }
  })
})
// dataLayer stores `arguments` objects; read them positionally instead.
const consentRead = await page.evaluate(() => {
  const dl = Array.isArray(window.dataLayer) ? window.dataLayer : []
  const out = []
  for (const e of dl) {
    if (e && e.length >= 3 && e[0] === 'consent') {
      out.push({ command: e[1], state: e[2] })
    }
  }
  return out
})
console.log(`[7] consent commands :`)
consentRead.forEach((c) => console.log(`      gtag('consent','${c.command}', ${JSON.stringify(c.state)})`))

const cookiesPreConsent = (await context.cookies()).filter((c) => /^_ga/.test(c.name))
console.log(`[8] _ga cookies pre-consent : ${cookiesPreConsent.length}`)
const collectsPreConsent = collectRequests.length
console.log(`[9] collect reqs pre-consent: ${collectsPreConsent}`)

// --- accept analytics -----------------------------------------------------
if (banner.present) {
  await page.getByRole('button', { name: /accept all/i }).click()
  await page.waitForTimeout(5000)
  console.log(`[10] accepted consent at ${new Date().toISOString()}`)
} else {
  console.log(`[10] cannot accept — banner absent`)
}

const consentAfter = await page.evaluate(() => {
  const dl = Array.isArray(window.dataLayer) ? window.dataLayer : []
  const out = []
  for (const e of dl) {
    if (e && e.length >= 3 && e[0] === 'consent' && e[1] === 'update') out.push(e[2])
  }
  return out
})
console.log(`[11] consent update  : ${JSON.stringify(consentAfter)}`)

const cookiesPost = (await context.cookies()).filter((c) => /^_ga/.test(c.name))
console.log(`[12] _ga cookies post-consent: ${cookiesPost.length}`)
cookiesPost.forEach((c) => console.log(`      ${c.name}=${String(c.value).slice(0, 28)}…`))

// --- did a collect request actually fire? --------------------------------
const collectsAll = collectRequests.map((c) => c.url)
console.log(`[13] collect requests total : ${collectsAll.length} (pre-consent ${collectsPreConsent})`)
const postConsent = collectsAll.filter((u) => !u.includes('_ga') || true).slice(-4)
postConsent.forEach((u) => console.log(`      ${u.slice(0, 150)}`))

const gtagResp = pageResponses.filter((r) => isGtag(r.url))
console.log(`[14] gtag responses  :`)
gtagResp.forEach((r) => console.log(`      HTTP ${r.status}  ${r.url.slice(0, 110)}`))
const collectResp = pageResponses.filter((r) => isCollect(r.url))
console.log(`[15] collect responses:`)
collectResp.forEach((r) => console.log(`      HTTP ${r.status}  ${r.url.slice(0, 110)}`))

// --- verdict --------------------------------------------------------------
console.log(`\n=== VERDICT ===`)
const gtagLoaded = gtagResp.some((r) => r.status >= 200 && r.status < 400)
const collectFired = collectResp.some((r) => r.status >= 200 && r.status < 400)
const consentUpdated = consentAfter.some(
  (s) => s && (s.analytics_storage === 'granted' || s.ad_storage === 'granted'),
)
const gaCookies = cookiesPost.length > 0

console.log(`gtag.js loads            : ${gtagLoaded ? 'PASS' : 'FAIL'}`)
console.log(`ga cookies set           : ${gaCookies ? 'PASS' : 'FAIL'}`)
console.log(`consent update applied   : ${consentUpdated ? 'PASS' : 'FAIL'}`)
console.log(`/g/collect emitted       : ${collectFired ? 'PASS' : 'FAIL'}`)

await browser.close()

const ok = gtagLoaded && collectFired
console.log(`\nANALYTICS COLLECTION: ${ok ? 'WORKING' : 'BROKEN'}`)
process.exit(ok ? 0 : 1)
