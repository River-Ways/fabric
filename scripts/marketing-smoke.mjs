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

  // Keep this smoke test aligned with the canonical public homepage rather
  // than retired section IDs and copy from the previous marketing redesign.
  await page.getByRole('heading', { name: /Run your business\. Not five different systems\./i }).waitFor()
  await page.locator('#relationship-map').waitFor()
  await page.getByRole('heading', { name: /The tools your business needs\. Working together\./i }).waitFor()
  if (await page.getByRole('link', { name: /see pricing/i }).count() < 1) {
    throw new Error('Expected a canonical pricing CTA on the marketing page')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.getByRole('link', { name: /get started/i }).first().click()
  await page.waitForURL(/\/signup(?:\?|$)/)
  await page.getByRole('heading', { name: /What brings you to Avenize\?/i }).waitFor()
  await page.getByRole('button', { name: /Set up a workspace/i }).click()
  await page.getByRole('button', { name: /Create my workspace/i }).waitFor()

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
