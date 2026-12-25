import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => { if (message.type() === 'error') consoleErrors.push(message.text()) })
page.on('pageerror', (error) => pageErrors.push(error.message))
try {
  const response = await page.goto(baseUrl, { waitUntil: 'networkidle' })
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)

  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor({ state: 'visible' })
  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor({ state: 'visible' })
  }

  const pricingLink = page.getByRole('link', { name: /pricing/i }).first()
  await pricingLink.waitFor({ state: 'visible' })
  await pricingLink.evaluate((link) => {
    if (link.getAttribute('href') !== '/pricing') throw new Error('Pricing navigation must point to the canonical /pricing route')
  })

  const signupLink = page.getByRole('link', { name: /Start with Avenize/i }).first()
  await signupLink.waitFor({ state: 'visible' })
  await signupLink.evaluate((link) => {
    if (link.getAttribute('href') !== '/signup') throw new Error('Primary marketing CTA must point to /signup')
  })

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // Do not navigate into the auth application here: this public-page smoke test
  // intentionally runs without production Supabase credentials. Auth readiness
  // is checked by its dedicated deployment/security gates.

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
