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
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)

  // Assert the current canonical landing page, not the retired modal-based
  // marketing experience that this smoke test previously expected.
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()
  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor()
  }

  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected the canonical Pricing navigation link')
  }
  const signupLink = page.getByRole('link', { name: /Start with Avenize/i }).first()
  if (await signupLink.count() < 1) throw new Error('Expected the canonical Start with Avenize CTA')

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await signupLink.click()
  await page.waitForURL((url) => url.pathname === '/signup')

  // This workflow intentionally builds without Auth credentials: it checks the
  // public marketing experience, not live authentication. The separate Vercel
  // Preview artifact gate requires real staging Supabase configuration.
  const expectedPublicBuildWarning = /^\\[Avenize\\] Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY\\./
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !expectedPublicBuildWarning.test(message),
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\\n${blockingErrors.join('\\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
