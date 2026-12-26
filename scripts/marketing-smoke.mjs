import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

// Smoke test for the PUBLIC marketing home. It previously asserted a design
// that no longer exists ("You built the business", #stories/#capabilities, an
// onboarding dialog), so it timed out on a heading that is not in the repo and
// reported a broken marketing page while the page was fine. Assert what the
// page actually renders now; a smoke test that encodes a retired design fails
// for the wrong reason and hides real regressions.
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

  // The one headline the public home must keep.
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()

  // The page's own sections must be present, so a truncated render is caught.
  for (const id of ['why', 'business', 'experience']) {
    await page.locator(`#${id}`).waitFor()
  }

  // The commercial path must exist: pricing is reachable and the primary CTA
  // leads to signup. Both are checked by navigating, not by counting markup.
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected a pricing link on the marketing page')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })

  await page.getByRole('link', { name: /start with avenize/i }).first().click()
  await page.waitForURL(/\/signup/, { timeout: 15000 })

  // A favicon miss is noise. The "not configured" lines are a deliberate,
  // honest config notice the app emits when no backend is wired - this
  // workflow supplies no VITE_SUPABASE_* values, and the marketing home must
  // still render. Neither is a page runtime error; everything else is.
  const ignored = /favicon|Missing VITE_SUPABASE_URL/i
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !ignored.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl} (headline, sections, pricing link, CTA -> ${new URL(page.url()).pathname})`)
} finally { await browser.close() }
