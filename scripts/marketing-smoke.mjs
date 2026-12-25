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
  const pricingLink = page.getByRole('link', { name: /pricing/i }).first()
  await pricingLink.waitFor()
  if (await pricingLink.getAttribute('href') !== '/pricing') throw new Error('Expected the canonical /pricing destination')
  const signupLink = page.locator('a[href="/signup"]').first()
  await signupLink.waitFor()
  await signupLink.click()
  await page.waitForURL(/\/signup(?:\?.*)?$/)

  await page.goto(new URL('/delete-account', baseUrl).toString())
  await page.getByRole('heading', { name: /account deletion/i }).waitFor()
  await page.getByLabel(/account email/i).waitFor()
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
