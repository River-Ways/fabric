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

  // Assert the current canonical LandingCanonical experience rather than the
  // retired marketing shell's headings, anchors and modal onboarding flow.
  await page.getByRole('heading', { level: 1, name: /Your business is connected/i }).waitFor()
  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor()
  }
  if (await page.locator('a[href="/pricing"]').count() < 1) {
    throw new Error('Expected a canonical Pricing link on the marketing page')
  }

  // Exercise the perspective tabs and connected-business map, not just static
  // page presence, so the smoke test protects the actual interactive surface.
  await page.getByRole('tab', { name: /Understand/i }).click()
  await page.getByRole('tabpanel').getByRole('heading', { name: /Understand why it matters/i }).waitFor()

  await page.locator('.av-map-node--work').click()
  await page.getByText('Projects reveal their dependencies.').waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.locator('a[href="/signup"]').first().click()
  await page.waitForURL(/\/signup(?:\?.*)?$/)

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
