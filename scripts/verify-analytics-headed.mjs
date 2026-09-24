#!/usr/bin/env node
/**
 * Headed production analytics verification (Phase 2) — Cloudflare-safe variant.
 *
 * The production marketing surface (avenize.com) sits behind a Cloudflare
 * managed challenge, which a headless browser cannot clear. This script runs a
 * full (headed) Chromium under Xvfb, waits for any challenge to resolve, then
 * measures the GA4 chain exactly as a real visitor's browser would.
 *
 * Every verdict is an observed network request or evaluated page value.
 *
 * Usage: node scripts/verify-analytics-headed.mjs [baseUrl] [--keep-open-ms=N]
 */
import { chromium } from 'playwright'

const args = process.argv.slice(2)
const BASE = args.find((a) => a.startsWith('http')) || 'https://avenize.com'
const keepOpen = Number((args.find((a) => a.startsWith('--keep-open-ms=')) || '').split('=')[1] || 0)
const MEASUREMENT_ID = 'G-Y3Z19CEEP8'

const gtagResponses = []
const collectResponses = []
const collectRequests = []
const failed = []

const isGtag = (u) => /googletagmanager\.com/.test(u)
const isCollect = (u) => /google-analytics\.com|\/g\/collect/.test(u)

console.log(`\n=== HEADED PRODUCTION ANALYTICS VERIFICATION ===`)
console.log(`target      : ${BASE}`)
console.log(`expected id : ${MEASUREMENT_ID}`)
console.log(`started     : ${new Date().toISOString()}\n`)

const browser = await chromium.launch({
  headless: false,
  args: ['--disable-blink-features=AutomationControlled', '--no-sandbox'],
})
const context = await browser.newContext({
  viewport: { width: 1366, height: 900 },
  locale: 'en-US',
  timezoneId: 'Africa/Lagos',
})
await context.addInitScript(() => {
  Object.defineProperty(navigator, 'webdriver', { get: () => undefined })
})
const page = await context.newPage()

page.on('response', (res) => {
  const u = res.url()
  if (isGtag(u)) gtagResponses.push({ url: u, status: res.status() })
  if (isCollect(u)) collectResponses.push({ url: u, status: res.status() })
})
page.on('request', (req) => {
  if (isCollect(req.url())) collectRequests.push(req.url())
})
page.on('requestfailed', (req) => {
  if (isGtag(req.url()) || isCollect(req.url())) {
    failed.push({ url: req.url(), err: req.failure()?.errorText })
  }
})

let status = null
try {
  const r = await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 45000 })
  status = r?.status() ?? null
  console.log(`[1] navigation : HTTP ${status}`)
} catch (e) {
  console.log(`[1] navigation : ERROR ${e.message.slice(0, 80)}`)
}

// Wait out any Cloudflare interstitial ("Just a moment...").
const waitStart = Date.now()
let challengeSeen = false
while (Date.now() - waitStart < 40000) {
  const title = await page.title().catch(() => '')
  if (/just a moment|checking your browser|attention required/i.test(title)) {
    if (!challengeSeen) {
      challengeSeen = true
      console.log(`[2] challenge  : detected ("${title.slice(0, 40)}") — waiting…`)
    }
    await page.waitForTimeout(2500)
    continue
  }
  break
}
const finalTitle = await page.title().catch(() => '')
console.log(`[3] final title: "${finalTitle.slice(0, 70)}"  url=${page.url()}`)

const dom = await page.evaluate((mid) => {
  const scripts = Array.from(document.querySelectorAll('script[src]')).map((s) => s.src)
  return {
    gtagTags: scripts.filter((s) => s.includes('googletagmanager.com')),
    hasId: document.documentElement.innerHTML.includes(mid),
    gtagFn: typeof window.gtag,
    hasRoot: Boolean(document.querySelector('#root')),
    challenge: /cdn-cgi\/challenge-platform/.test(document.documentElement.innerHTML),
  }
}, MEASUREMENT_ID)

console.log(`[4] app root   : ${dom.hasRoot ? 'present' : 'MISSING'}`)
console.log(`[5] gtag tags  : ${dom.gtagTags.length}`)
dom.gtagTags.forEach((t) => console.log(`      ${t}`))
console.log(`[6] id in DOM  : ${dom.hasId}`)
console.log(`[7] window.gtag: ${dom.gtagFn}`)

const consent = await page.evaluate(() => {
  const dl = Array.isArray(window.dataLayer) ? window.dataLayer : []
  const out = []
  for (const e of dl) if (e && e.length >= 3 && e[0] === 'consent') out.push({ cmd: e[1], state: e[2] })
  return out
})
console.log(`[8] consent    :`)
consent.forEach((c) => console.log(`      '${c.cmd}' -> ${JSON.stringify(c.state)}`))

const cPre = (await context.cookies()).filter((c) => /^_ga/.test(c.name))
console.log(`[9] _ga cookies pre-consent : ${cPre.length}`)

// Accept analytics if the banner is present.
const accept = page.getByRole('button', { name: /accept all/i }).first()
let accepted = false
try {
  if (await accept.isVisible({ timeout: 6000 })) {
    await accept.click()
    accepted = true
    console.log(`[10] accepted consent at ${new Date().toISOString()}`)
  } else {
    console.log(`[10] consent banner not visible`)
  }
} catch {
  console.log(`[10] consent banner not found`)
}

await page.waitForTimeout(8000)
if (keepOpen) await page.waitForTimeout(keepOpen)

const consentUpd = await page.evaluate(() => {
  const dl = Array.isArray(window.dataLayer) ? window.dataLayer : []
  const out = []
  for (const e of dl) if (e && e.length >= 3 && e[0] === 'consent' && e[1] === 'update') out.push(e[2])
  return out
})
console.log(`[11] consent update : ${JSON.stringify(consentUpd)}`)

const cPost = (await context.cookies()).filter((c) => /^_ga/.test(c.name))
console.log(`[12] _ga cookies post-consent : ${cPost.length}`)
cPost.forEach((c) => console.log(`      ${c.name}`))

console.log(`[13] collect requests : ${collectRequests.length}`)
collectRequests.slice(-3).forEach((u) => console.log(`      ${u.slice(0, 130)}`))
console.log(`[14] collect responses:`)
collectResponses.forEach((r) => console.log(`      HTTP ${r.status}  ${r.url.slice(0, 100)}`))
console.log(`[15] gtag responses  :`)
gtagResponses.forEach((r) => console.log(`      HTTP ${r.status}  ${r.url.slice(0, 100)}`))
if (failed.length) {
  console.log(`[16] failed requests :`)
  failed.slice(0, 5).forEach((f) => console.log(`      ${f.err}  ${f.url.slice(0, 90)}`))
}

await browser.close()

const gtagOk = gtagResponses.some((r) => r.status >= 200 && r.status < 400)
const collectOk = collectResponses.some((r) => r.status >= 200 && r.status < 400)
const consented = consentUpd.some((s) => s && s.analytics_storage === 'granted')

console.log(`\n=== VERDICT ===`)
console.log(`cloudflare challenge seen : ${challengeSeen}`)
console.log(`app bundle loaded         : ${dom.hasRoot}`)
console.log(`gtag.js loads             : ${gtagOk ? 'PASS' : 'FAIL'}`)
console.log(`consent update applied    : ${consented ? 'PASS' : 'FAIL'}`)
console.log(`/g/collect emitted        : ${collectOk ? 'PASS' : 'FAIL'}`)

if (!dom.hasRoot && challengeSeen) {
  console.log(`\nANALYTICS COLLECTION: NOT TESTABLE — app never loaded (challenge unresolved)`)
  process.exit(2)
}
const ok = gtagOk && collectOk && consented
console.log(`\nANALYTICS COLLECTION: ${ok ? 'WORKING' : 'BROKEN'}`)
process.exit(ok ? 0 : 1)
