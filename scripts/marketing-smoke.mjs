import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const pageErrors = []
await mkdir('artifacts/perf', { recursive: true })
page.on('pageerror', (error) => pageErrors.push(error.message))
try {
  const response = await page.goto(baseUrl, { waitUntil: 'domcontentloaded' })
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)

  // Assert the current canonical landing page, not a retired marketing layout.
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected canonical pricing navigation on the marketing page')
  }

  const signupLink = page.getByRole('link', { name: /Start with Avenize/i }).first()
  await signupLink.waitFor()
  await signupLink.click()
  await page.waitForURL((url) => url.pathname === '/signup')
  await page.getByRole('heading', { name: /Choose how you want to start/i }).waitFor()
  await page.getByRole('button', { name: /Set up a workspace/i }).waitFor()
  await page.getByRole('button', { name: /Join my organization/i }).waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  if (pageErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${pageErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
