import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/marketing/'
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

  // Exercise the hand-authored public marketing artifact copied from
  // public/marketing/index.html, not the authenticated React SPA shell.
  await page.getByRole('heading', { name: /Run your business\.\s*Not five different systems\./i }).waitFor()
  await page.getByRole('heading', { name: /Know what’s happening\.\s*Know what to do next\./i }).waitFor()
  await page.getByRole('heading', { name: /The tools your business needs\.\s*Working together\./i }).waitFor()
  await page.getByRole('heading', { name: /Questions, answered\./i }).waitFor()

  const pricingLink = page.getByRole('link', { name: /see pricing/i }).first()
  if (await pricingLink.count() !== 1 || await pricingLink.getAttribute('href') !== '/pricing') {
    throw new Error('Expected the public marketing page to expose its canonical /pricing link')
  }

  const signupLink = page.getByRole('link', { name: /get started/i }).first()
  if (await signupLink.getAttribute('href') !== '/signup') {
    throw new Error('Expected the public marketing page to link directly to /signup')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
