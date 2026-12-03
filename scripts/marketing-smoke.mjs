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
  await page.getByRole('heading', { name: /Your business is connected\.\s*Now make it clear\./i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) throw new Error('Expected canonical /pricing navigation link on the marketing page')
  await page.getByRole('link', { name: /start with avenize/i }).first().click()
  await page.waitForURL('**/signup')
  await page.getByRole('heading', { name: /what brings you to avenize/i }).waitFor()
  await page.getByRole('button', { name: /set up a workspace/i }).click()
  await page.getByRole('heading', { name: /set up your business/i }).waitFor()
  await page.getByPlaceholder('Acme Nigeria Ltd').waitFor()
  await page.getByPlaceholder('Chinedu Okonkwo').waitFor()
  await page.getByPlaceholder('you@company.com').waitFor()
  await page.getByPlaceholder('Min. 8 characters').waitFor()
  await page.getByRole('button', { name: /create my workspace/i }).waitFor()
  if (!(await page.getByRole('button', { name: /create my workspace/i }).isDisabled())) throw new Error('Signup must not submit an empty workspace form')
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // CI deliberately supplies no production Supabase credentials for this public-surface smoke.
  // The app's explicit missing-config diagnostic is expected; all other console/page errors fail.
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !/Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY/.test(message)
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
