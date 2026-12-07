import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/marketing/index.html'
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

  // The production marketing surface is the static public/marketing shell,
  // not the React app's legacy onboarding wizard. Assert its actual contract.
  await page.getByRole('heading', { name: /Run your business\. Not five different systems\./i }).waitFor()
  await page.locator('#relationship-map').waitFor()
  await page.getByRole('link', { name: /pricing/i }).first().waitFor()
  await page.getByRole('link', { name: /get started/i }).first().waitFor()

  const signupLinks = page.getByRole('link', { name: /get started/i })
  if (await signupLinks.count() < 1) throw new Error('Expected a signup CTA on the marketing page')
  const signupHref = await signupLinks.first().getAttribute('href')
  if (signupHref !== '/signup') throw new Error(`Expected signup CTA to target /signup, received ${signupHref}`)

  const pricingLinks = page.getByRole('link', { name: /pricing/i })
  if (await pricingLinks.count() < 1) throw new Error('Expected a pricing link on the marketing page')
  const pricingHref = await pricingLinks.first().getAttribute('href')
  if (pricingHref !== '/pricing') throw new Error(`Expected pricing link to target /pricing, received ${pricingHref}`)

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for canonical static marketing shell at ${baseUrl}`)
} finally {
  await browser.close()
}
