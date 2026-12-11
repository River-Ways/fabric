import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
const placeholderBackendRequests = []
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => { if (message.type() === 'error') consoleErrors.push(message.text()) })
page.on('pageerror', (error) => pageErrors.push(error.message))
page.on('request', (request) => {
  try {
    if (new URL(request.url()).hostname === 'placeholder.supabase.co') {
      placeholderBackendRequests.push(`${request.method()} ${request.url()}`)
    }
  } catch { /* Ignore non-URL request metadata; Playwright supplies valid URLs. */ }
})
try {
  const response = await page.goto(baseUrl, { waitUntil: 'networkidle' })
  if (!response || !response.ok()) throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)

  // Assert the canonical LandingCanonical page, not copy from a retired
  // marketing shell or onboarding modal.
  await page.getByRole('heading', { name: /Your business is connected/i, level: 1 }).waitFor()
  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor()
  }

  const pricingLink = page.locator('a[href="/pricing"]').first()
  if (await pricingLink.count() !== 1) throw new Error('Expected a canonical /pricing link on the marketing page')
  const signupLink = page.getByRole('link', { name: /Start with Avenize/i }).first()
  if (await signupLink.count() !== 1) throw new Error('Expected the primary Start with Avenize signup CTA')

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await signupLink.click()
  await page.waitForURL(/\/signup(?:[?#]|$)/)

  const allowBackendlessPreview = process.env.ALLOW_BACKENDLESS_MARKETING_PREVIEW === '1'
  const missingSupabaseConfig = /^\\[Avenize\\] Missing VITE_SUPABASE_URL \\/ VITE_SUPABASE_ANON_KEY\\. The app will not connect\\. Copy \\.env\\.example to \\.env and fill it in\\.$/
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !(allowBackendlessPreview && missingSupabaseConfig.test(message))
  )
  if (placeholderBackendRequests.length) {
    throw new Error(`Marketing route attempted to contact the placeholder Supabase project:\\n${placeholderBackendRequests.join('\\n')}`)
  }
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\\n${blockingErrors.join('\\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
