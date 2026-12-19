#!/usr/bin/env node
/**
 * Brand isolation verification.
 *
 * The public identity must be the stylesheet identity, and a tenant's colours
 * must appear only inside a signed-in business. This proves that behaviourally:
 * it reads the *inline* custom properties the branding layer writes, not just
 * the computed value, because an inline override is exactly how a tenant colour
 * leaks onto avenize.com.
 *
 *   E2E_EMAIL=... E2E_PASSWORD=... node scripts/verify-brand-isolation.mjs
 *
 * Exits 0 on PASS, 1 on FAIL, 2 when it cannot run (no credentials).
 */
import { chromium } from 'playwright'
import { mkdirSync } from 'node:fs'

const BASE = process.env.VERIFY_BASE_URL || 'http://localhost:4173'
const EMAIL = process.env.E2E_EMAIL || ''
const PASSWORD = process.env.E2E_PASSWORD || ''
const OUT = '.artifacts/brand'
const NEUTRAL = ['#111111', '#111', 'rgb(17, 17, 17)']

const results = []
function check(name, ok, detail) {
  results.push({ name, ok, detail })
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`)
}

function inlinePrimary() {
  return document.documentElement.style.getPropertyValue('--av-primary').trim()
}
function computed(name) {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim()
}

async function main() {
  if (!EMAIL || !PASSWORD) {
    console.log('BLOCKED: set E2E_EMAIL and E2E_PASSWORD to a real test account.')
    console.log('Nothing was verified. This is not a pass.')
    process.exit(2)
  }
  mkdirSync(OUT, { recursive: true })
  const stamp = new Date().toISOString().replace(/[:.]/g, '-')
  const browser = await chromium.launch()
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } })

  // 1. Public surface: no inline override, neutral computed primary.
  await page.goto(`${BASE}/pricing`, { waitUntil: 'networkidle' })
  const publicInline = await page.evaluate(inlinePrimary)
  const publicPrimary = await page.evaluate(() => computed('--av-primary'))
  await page.screenshot({ path: `${OUT}/${stamp}-public.png` })
  check('public surface has no inline brand override', publicInline === '', `inline="${publicInline}"`)
  check('public primary is the neutral identity', NEUTRAL.includes(publicPrimary), `primary=${publicPrimary}`)

  // 2. Sign in and reach the workspace.
  await page.goto(`${BASE}/login`, { waitUntil: 'networkidle' })
  await page.fill('input[type="email"], input[name="email"]', EMAIL)
  await page.fill('input[type="password"], input[name="password"]', PASSWORD)
  await page.keyboard.press('Enter')
  await page.waitForURL(/\/app/, { timeout: 30000 }).catch(() => {})
  await page.waitForTimeout(2500)
  const inApp = /\/app/.test(page.url())
  check('signed in and reached the workspace', inApp, page.url().replace(BASE, ''))
  if (inApp) {
    await page.screenshot({ path: `${OUT}/${stamp}-workspace.png` })
    const appInline = await page.evaluate(inlinePrimary)
    console.log(`INFO  workspace inline --av-primary = "${appInline}" (empty means the business has no branding row)`)
  }

  // 3. Sign out: the tenant colours must be gone, not merely hidden.
  await page.goto(`${BASE}/app/settings`, { waitUntil: 'networkidle' }).catch(() => {})
  await page.evaluate(async () => {
    const keys = Object.keys(localStorage).filter((k) => k.includes('auth-token'))
    keys.forEach((k) => localStorage.removeItem(k))
  })
  await page.goto(`${BASE}/pricing`, { waitUntil: 'networkidle' })
  await page.waitForTimeout(1500)
  const afterInline = await page.evaluate(inlinePrimary)
  const afterPrimary = await page.evaluate(() => computed('--av-primary'))
  await page.screenshot({ path: `${OUT}/${stamp}-after-signout.png` })
  check('sign-out removed the inline brand override', afterInline === '', `inline="${afterInline}"`)
  check('public primary returns to neutral after sign-out', NEUTRAL.includes(afterPrimary), `primary=${afterPrimary}`)

  await browser.close()
  const failed = results.filter((r) => !r.ok)
  console.log(`\n${results.length - failed.length}/${results.length} checks passed — evidence in ${OUT}/${stamp}-*.png`)
  process.exit(failed.length ? 1 : 0)
}

main().catch((error) => {
  console.error('FAIL: verification crashed —', error.message)
  process.exit(1)
})
