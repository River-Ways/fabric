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
  if (!response || !response.ok()) throw new Error('Marketing page returned ' + (response ? response.status() : 'no response'))

  // Assert the current canonical marketing experience rather than the retired
  // stories/capabilities/pricing layout and onboarding modal.
  await page.getByRole('heading', { name: /Your business is connected\./i }).waitFor()
  for (const section of ['why', 'business', 'experience']) {
    await page.locator('#' + section).waitFor()
  }
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected a pricing navigation link on the canonical marketing page')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  await page.waitForURL((url) => url.pathname === '/signup')
  await page.getByRole('heading', { name: /What brings you to Avenize\?/i }).waitFor()
  await page.getByRole('button', { name: /Set up a workspace/i }).click()
  await page.getByRole('heading', { name: /Set up your business/i }).waitFor()

  const blockingConsoleErrors = consoleErrors.filter((message) => !/favicon|Failed to load resource: net::ERR_/i.test(message))
  const blockingErrors = [...blockingConsoleErrors, ...pageErrors]
  if (blockingErrors.length) throw new Error('Marketing smoke found runtime errors:\n' + blockingErrors.join('\n'))
  console.log('Marketing smoke passed for ' + baseUrl)
} finally { await browser.close() }
