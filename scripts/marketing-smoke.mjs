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
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status ?? 'no response'}`)
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) throw new Error('Expected a canonical pricing link on the marketing page')

  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  const dialog = page.getByRole('dialog')
  await dialog.getByRole('heading', { name: /What kind of business are you running/i }).waitFor()
  await dialog.getByRole('button', { name: /Services & consulting/i }).click()
  await dialog.getByRole('button', { name: /^Next$/i }).click()
  await dialog.getByRole('button', { name: /1–5 people/i }).click()
  await dialog.getByRole('button', { name: /^Next$/i }).click()
  await dialog.getByRole('button', { name: /Know what is happening/i }).click()
  await dialog.getByRole('button', { name: /Continue to free setup/i }).click()
  await page.waitForURL(/\/signup\?from=marketing-onboarding/)
  const preSignup = await page.evaluate(() => {
    try { return JSON.parse(localStorage.getItem('avenize_pre_signup') || 'null') } catch { return null }
  })
  if (preSignup?.industry !== 'services' || preSignup?.teamSize !== '1-5' || preSignup?.firstWin !== 'visibility') {
    throw new Error('Pre-signup answers were not persisted for the signup handoff')
  }
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}: canonical landing page, three-step pre-signup and persisted handoff verified.`)
} finally { await browser.close() }
