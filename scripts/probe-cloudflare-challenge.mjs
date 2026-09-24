#!/usr/bin/env node
/**
 * Cloudflare challenge probe (Phase 3).
 *
 * Determines whether a real browser engine can reach the Avenize marketing
 * surface, or whether the Cloudflare managed challenge blocks it. The
 * distinction matters: if the challenge is served instead of the app, then the
 * app bundle (and therefore gtag.js) never loads, and Cloudflare records a
 * request that GA4 can never see.
 *
 * Usage: node scripts/probe-cloudflare-challenge.mjs [url]
 */
import { chromium } from 'playwright'

const target = process.argv[2] || 'https://avenize.com'
const TIMEOUT_MS = 45000

const browser = await chromium.launch({ headless: true })
const context = await browser.newContext({
  viewport: { width: 1366, height: 900 },
  userAgent:
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.0.0 Safari/537.36',
})
const page = await context.newPage()

const seen = []
page.on('response', (res) => {
  const u = res.url()
  if (u.startsWith('http')) seen.push({ url: u, status: res.status() })
})

console.log(`\n=== CLOUDFLARE CHALLENGE PROBE ===`)
console.log(`target : ${target}`)
console.log(`started: ${new Date().toISOString()}\n`)

let firstStatus = null
try {
  const resp = await page.goto(target, { waitUntil: 'domcontentloaded', timeout: 30000 })
  firstStatus = resp?.status() ?? null
  console.log(`initial navigation : HTTP ${firstStatus}`)
} catch (e) {
  console.log(`initial navigation : ERROR ${e.message.slice(0, 90)}`)
}

const started = Date.now()
let solved = false
let lastTitle = ''

while (Date.now() - started < TIMEOUT_MS) {
  lastTitle = await page.title().catch(() => '')
  const challenged = /just a moment|attention required|checking your browser/i.test(lastTitle)
  if (!challenged && lastTitle) {
    solved = true
    break
  }
  // Turnstile reacts to real pointer movement; nudge it without bypassing.
  await page.mouse.move(200 + Math.random() * 300, 200 + Math.random() * 200).catch(() => {})
  await page.waitForTimeout(2500)
}

const finalUrl = page.url()
const finalTitle = await page.title().catch(() => '')
const cookies = await context.cookies()
const cfClearance = cookies.filter((c) => c.name === 'cf_clearance')

console.log(`elapsed            : ${((Date.now() - started) / 1000).toFixed(1)}s`)
console.log(`final url          : ${finalUrl}`)
console.log(`final title        : "${finalTitle.slice(0, 70)}"`)
console.log(`cf_clearance cookie: ${cfClearance.length ? `issued (domain ${cfClearance[0].domain})` : 'NONE'}`)

const appAssets = seen.filter((s) => /\/assets\/|gtag|googletagmanager|google-analytics/.test(s.url))
console.log(`app/analytics assets requested : ${appAssets.length}`)
appAssets.slice(0, 6).forEach((a) => console.log(`   HTTP ${a.status}  ${a.url.slice(0, 100)}`))

// Did the actual application HTML load, or only the challenge shell?
const htmlHasApp = await page
  .evaluate(() => {
    const html = document.documentElement.innerHTML
    return {
      hasGtag: html.includes('googletagmanager'),
      hasAppRoot: Boolean(document.querySelector('#root')),
      hasChallengeScript: /cdn-cgi\/challenge-platform/.test(html),
      len: html.length,
    }
  })
  .catch(() => ({ hasGtag: false, hasAppRoot: false, hasChallengeScript: false, len: 0 }))

console.log(`\npage contents:`)
console.log(`   app root present   : ${htmlHasApp.hasAppRoot}`)
console.log(`   gtag in HTML       : ${htmlHasApp.hasGtag}`)
console.log(`   challenge script   : ${htmlHasApp.hasChallengeScript}`)

await browser.close()

console.log(`\n=== VERDICT ===`)
if (solved && htmlHasApp.hasAppRoot) {
  console.log(`CHALLENGE: PASSED — real browser reaches the application`)
  console.log(`ANALYTICS: app HTML loaded; gtag ${htmlHasApp.hasGtag ? 'present' : 'ABSENT'}`)
  process.exit(0)
}
console.log(`CHALLENGE: NOT PASSED — the application never loaded`)
console.log(`IMPLICATION: requests reaching Cloudflare are recorded by Cloudflare but`)
console.log(`             never reach the app bundle, so GA4 cannot record them`)
process.exit(2)
