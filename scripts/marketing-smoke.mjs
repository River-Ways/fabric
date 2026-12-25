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
  } catch { /* Playwright supplies valid request URLs. */ }
})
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

  // Backend-free marketing preview is allowed only by explicit workflow opt-in.
  // Production/Cloudflare deploy checks still require real Supabase build config.
  const allowBackendlessPreview = process.env.ALLOW_BACKENDLESS_MARKETING_PREVIEW === '1'
  const missingSupabaseConfig = /^\\[Avenize\\] Missing VITE_SUPABASE_URL \\/ VITE_SUPABASE_ANON_KEY\\. The app will not connect\\. Copy \\.env\\.example to \\.env and fill it in\\.$/
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !(allowBackendlessPreview && missingSupabaseConfig.test(message))
  )
  if (placeholderBackendRequests.length) {
    throw new Error(`Marketing route attempted to contact the placeholder Supabase project:\\n${placeholderBackendRequests.join('\\n')}`)
  }
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
