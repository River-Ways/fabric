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
  // Assert the current canonical landing experience, not the retired marketing wizard.
  await page.getByRole('heading', { name: /Your business is connected\.\s*Now make it clear\./i }).waitFor()
  for (const section of ['#why', '#business', '#experience']) await page.locator(section).waitFor()
  const pricing = page.locator('a[href="/pricing"]').first()
  await pricing.waitFor({ state: 'visible' })
  const signup = page.getByRole('link', { name: /Start with Avenize/i }).first()
  await signup.waitFor({ state: 'visible' })
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // Navigation-only signup smoke: do not submit forms, create accounts or write data.
  await signup.click()
  await page.waitForURL((url) => new URL(url).pathname === '/signup')
  await page.screenshot({ path: 'artifacts/perf/marketing-signup-entry.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
