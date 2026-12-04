import { chromium, expect } from '@playwright/test'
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
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  await page.locator('#real-businesses-title').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) throw new Error('Expected canonical /pricing navigation link on the marketing page')
  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  await page.waitForURL(/\/signup(?:\?.*)?$/)
  await page.getByRole('button', { name: /Set up a workspace/i }).first().click()
  const continueSetup = page.getByRole('button', { name: /Continue to account setup/i })
  if (await continueSetup.count()) {
    await page.getByRole('button', { name: /6–15 people/i }).click()
    await page.getByRole('button', { name: /Win and manage more customers/i }).click()
    await continueSetup.click()
  }
  await expect(page.locator('input[type="email"]').first()).toBeVisible()
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const expectedPreviewConfigWarning = /^\[Avenize\] Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY\./
  // The performance workflow intentionally builds a public-only preview with no
  // Supabase credentials. This warning is expected in that isolated harness;
  // auth/session behavior is certified separately by environment-backed tests.
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !expectedPreviewConfigWarning.test(message)
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
