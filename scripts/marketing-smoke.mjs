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

  // Assert the current canonical landing page rather than the retired marketing
  // template. Keep these checks aligned with LandingCanonical.tsx.
  await page.getByRole('heading', { level: 1, name: /Your business is connected/i }).waitFor()
  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor()
  }
  if (await page.getByRole('link', { name: /Pricing/i }).count() < 1) {
    throw new Error('Expected the canonical Pricing navigation link')
  }
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })

  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  await page.waitForURL((url) => new URL(url).pathname === '/signup')

  // This smoke test covers the public marketing surface. The preview job does not
  // receive production Supabase credentials; that expected startup warning is
  // covered by the separate deployment-config gate, not treated as a page error.
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) &&
    !message.startsWith('[Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY.')
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
