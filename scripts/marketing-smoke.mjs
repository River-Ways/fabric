import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
const backendConfigMissing = !process.env.VITE_SUPABASE_URL || !process.env.VITE_SUPABASE_ANON_KEY
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => { if (message.type() === 'error') consoleErrors.push(message.text()) })
page.on('pageerror', (error) => pageErrors.push(error.message))
try {
  const response = await page.goto(baseUrl, { waitUntil: 'networkidle' })
  if (!response || !response.ok()) throw new Error('Marketing page returned ' + (response?.status() ?? 'no response'))

  // Assert the current canonical landing page, not the retired pre-signup
  // modal/hero copy. This keeps the smoke test coupled to the public journey.
  await page.getByRole('heading', { name: /Your business is connected.*Now make it clear/i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected a canonical pricing link on the marketing page')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  await page.waitForURL(/\/signup(?:\?|$)/)

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => {
    if (/favicon/i.test(message)) return false
    // This job validates the public marketing/signup route, not authenticated
    // backend connectivity. Treat only the app's explicit missing-public-env
    // diagnostic as an environment limitation when CI supplied no public keys.
    if (backendConfigMissing && message.startsWith('[Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY.')) return false
    return true
  })
  if (blockingErrors.length) throw new Error('Marketing smoke found runtime errors:\n' + blockingErrors.join('\n'))
  console.log('Marketing smoke passed for ' + baseUrl)
  if (backendConfigMissing) console.warn('Backend/authenticated flows were not certified: public Supabase build variables are absent in this CI job.')
} finally { await browser.close() }
