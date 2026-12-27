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

  // Assert the canonical landing page that is actually shipped by LandingCanonical.
  await page.getByRole('heading', { name: /Your business is connected\.\s*Now make it clear\./i }).waitFor()
  for (const section of ['why', 'business', 'experience']) {
    await page.locator(`#${section}`).waitFor({ state: 'attached' })
  }
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected the canonical pricing navigation link')
  }
  if (await page.locator('a[href="/signup"]').filter({ hasText: /Start with Avenize/i }).count() < 1) {
    throw new Error('The primary marketing CTA must lead to /signup')
  }
  if (await page.getByRole('link', { name: /Sign in/i }).getAttribute('href') !== '/login') {
    throw new Error('The marketing sign-in link must lead to /login')
  }

  // Exercise the public interactive sections without creating accounts or data.
  await page.getByRole('tab', { name: /Understand/i }).click()
  await page.getByRole('heading', { name: /Understand why it matters\./i }).waitFor()
  await page.getByRole('button', { name: /Work.*Implementation/i }).click()
  await page.getByText(/Projects reveal their dependencies\./i).waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  // The performance job intentionally runs without backend credentials: it
  // certifies the public marketing surface only. The explicit missing-backend
  // bootstrap diagnostic is expected here; all other console/page errors block.
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) &&
    !/^\\[Avenize\\] Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY\\./.test(message),
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
