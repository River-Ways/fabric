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
  await page.getByRole('heading', { name: /Run your business/i }).waitFor()
  await page.locator('#relationship-map').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) throw new Error('Expected canonical /pricing CTA on the marketing page')
  const cta = page.getByRole('link', { name: /get started/i }).first()
  if ((await cta.getAttribute('href')) !== '/signup') throw new Error('Expected Get started to link to /signup')
  await page.getByRole('button', { name: /Projects & tasks/i }).click()
  if (!/Projects reveal their dependencies/.test((await page.locator('#insight-title').textContent()) || '')) {
    throw new Error('Relationship map interaction did not update the insight copy')
  }
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
