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
  const response = await page.goto(baseUrl, { waitUntil: 'domcontentloaded' })
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)

  // Keep this smoke aligned with the current canonical landing page rather
  // than the retired "You built the business" / modal-onboarding experience.
  await page.getByRole('heading', { name: /Your business is connected\.\s*Now make it clear\./i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()

  const pricingLink = page.getByRole('link', { name: /pricing/i }).first()
  if (await pricingLink.count() < 1) throw new Error('Expected a visible Pricing navigation link')
  const signupLink = page.getByRole('link', { name: /Start with Avenize|Enter Avenize/i }).first()
  if (await signupLink.count() < 1) throw new Error('Expected a direct signup CTA on the marketing page')
  if (await signupLink.getAttribute('href') !== '/signup') throw new Error('The primary marketing CTA must lead directly to /signup')

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
