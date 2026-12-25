import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/marketing/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
const trackingRequests = []
page.on('request', (request) => { if (/connect\.facebook\.net|\/metrics\//i.test(request.url())) trackingRequests.push(request.url()) })
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => { if (message.type() === 'error') consoleErrors.push(message.text()) })
page.on('pageerror', (error) => pageErrors.push(error.message))
try {
  const response = await page.goto(baseUrl, { waitUntil: 'networkidle' })
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)
  await page.getByRole('heading', { name: /The Home of Human Progress/i }).waitFor()
  await page.getByRole('dialog', { name: /We value your privacy/i }).waitFor()
  if (await page.locator('meta[name="meta-pixel-id"]').count() !== 1) throw new Error('Expected configured Meta Pixel ID metadata')
  if (await page.locator('script[src="/marketing-consent.js"]').count() !== 1) throw new Error('Expected the consent controller')
  if (await page.locator('link[href="/marketing-consent.css"]').count() !== 1) throw new Error('Expected the consent stylesheet')
  if (trackingRequests.length) throw new Error('Optional tracking fired before consent')
  await page.locator('#relationship-map').waitFor()
  await page.locator('#insight-title').waitFor()
  await page.locator('#insight-copy').waitFor()
  if (await page.getByRole('link', { name: /Get started/i }).count() < 1) throw new Error('Expected canonical signup CTA on the marketing page')
  if (await page.getByRole('link', { name: /Pricing/i }).count() < 1) throw new Error('Expected canonical /pricing navigation on the marketing page')
  await page.getByRole('button', { name: /Reject all/i }).click()
  await page.getByRole('button', { name: /Cookie settings/i }).waitFor()
  await page.getByRole('button', { name: /Cookie settings/i }).click()
  await page.getByRole('button', { name: /Save preferences/i }).click()
  await page.getByRole('link', { name: /Get started/i }).first().click()
  await page.waitForURL(/\/signup(?:\?|$)/)
  const requestsAfterConsent = trackingRequests.length
  await page.goto(new URL('/download/', baseUrl).toString(), { waitUntil: 'networkidle' })
  await page.getByRole('heading', { name: /Run your business wherever you are/i }).waitFor()
  if (await page.getByRole('dialog', { name: /We value your privacy/i }).count() !== 0) throw new Error('Saved consent choice should persist across public routes')
  await page.getByRole('button', { name: /Cookie settings/i }).waitFor()
  if (trackingRequests.length !== requestsAfterConsent) throw new Error('Optional tracking fired after the saved rejection on the download page')
  if (await page.locator('script[src="/download.js"]').count() !== 1) throw new Error('Download page install prompt script is not externalized')
  if (await page.locator('link[href="/download.css"]').count() !== 1) throw new Error('Download page stylesheet is not externalized')
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // This job intentionally exercises the public marketing funnel without
  // staging credentials. Supabase configuration is a separate fail-closed
  // deploy preflight (verify:deploy-env); do not treat its exact diagnostic as
  // a marketing-page runtime defect or suppress any other browser error.
  const expectedUnconfiguredSupabase = '[Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY. The app will not connect. Copy .env.example to .env and fill it in.'
  const allBrowserErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  const blockingErrors = allBrowserErrors.filter((message) => message !== expectedUnconfiguredSupabase)
  if (allBrowserErrors.includes(expectedUnconfiguredSupabase)) {
    console.log('Supabase intentionally unconfigured in public marketing smoke; auth/deploy readiness remains fail-closed in verify:deploy-env.')
  }
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
