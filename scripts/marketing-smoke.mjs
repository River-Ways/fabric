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
  await page.getByRole('heading', { name: /You built the business/i }).waitFor()
  await page.locator('#stories').waitFor()
  await page.locator('#capabilities').waitFor()
  await page.locator('#pricing').waitFor()
  if (await page.getByRole('link', { name: /see pricing/i }).count() < 1) throw new Error('Expected canonical /pricing CTA on the marketing page')
  await page.getByRole('link', { name: /get started/i }).first().click()
  const dialog = page.getByRole('dialog')
  await dialog.getByRole('heading', { name: /what kind of business are you running/i }).waitFor()
  await dialog.getByRole('button', { name: /services & consulting/i }).click()
  await dialog.getByRole('button', { name: /^Next$/i }).click()
  await dialog.getByRole('button', { name: /1–5 people/i }).click()
  await dialog.getByRole('button', { name: /^Next$/i }).click()
  await dialog.getByRole('button', { name: /Know what is happening/i }).click()
  await dialog.getByRole('button', { name: /Continue to free setup/i }).click()
  await page.waitForURL(/\/signup\?from=marketing-onboarding/)
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // The launch-performance workflow exercises the public marketing/signup
  // journey without production credentials. The app intentionally reports
  // that authenticated data services are unavailable in this static preview;
  // do not mistake that expected configuration notice for a page runtime bug.
  const expectedStaticPreviewNotice = /^\\[Avenize\\] Missing VITE_SUPABASE_URL \\/ VITE_SUPABASE_ANON_KEY\\. The app will not connect\\. Copy \\.env\\.example to \\.env and fill it in\\.$/
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) &&
    !(process.env.ALLOW_STATIC_MARKETING_PREVIEW_WITHOUT_SUPABASE === '1' && expectedStaticPreviewNotice.test(message)),
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
