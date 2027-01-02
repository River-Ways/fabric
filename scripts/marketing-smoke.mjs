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

  // Verify the actual public landing page without submitting signup or
  // creating test accounts. The smoke must follow the shipped page contract.
  const heroHeading = page.locator('h1').first()
  await heroHeading.waitFor()
  const heroText = (await heroHeading.innerText()).replace(/\s+/g, ' ').trim()
  if (!heroText.includes('Your business is connected.') || !heroText.includes('Now make it clear.')) {
    throw new Error(`Unexpected marketing hero heading: ${heroText}`)
  }
  // The public marketing shell is a static route under /marketing/; the SPA
  // root is a separate entry point and does not contain those sections.

  const pricingLinks = page.locator('a[href="/pricing"]')
  if (await pricingLinks.count() < 1) throw new Error('Expected a working /pricing navigation link')

  const signupLinks = page.locator('a[href="/signup"]')
  if (await signupLinks.count() < 1) throw new Error('Expected a working /signup entry point')
  await page.getByRole('link', { name: /Get started/i }).first().waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })

  await page.goto(new URL('/marketing/', baseUrl).toString(), { waitUntil: 'networkidle' })
  await page.locator('#relationship-map').waitFor()
  await page.locator('#insight-title').waitFor()
  await page.screenshot({ path: 'artifacts/perf/marketing-shell.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)

  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
