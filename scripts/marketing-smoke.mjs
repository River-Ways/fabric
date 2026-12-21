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

  // Assert the current canonical landing-page contract. The old smoke test
  // expected removed #stories/#capabilities sections and an obsolete
  // multi-step modal; the current page uses #why/#business/#experience and
  // direct, explicit /signup and /pricing routes.
  await page.getByRole('heading', { name: /Your business is connected\. Now make it clear\./i }).waitFor()
  for (const section of ['why', 'business', 'experience']) {
    await page.locator(`#${section}`).waitFor()
  }

  const pricingLinks = page.getByRole('link', { name: /pricing/i })
  if (await pricingLinks.count() < 1) throw new Error('Expected canonical /pricing navigation link')
  if (await pricingLinks.first().getAttribute('href') !== '/pricing') {
    throw new Error('Pricing navigation must target /pricing')
  }

  const signupLinks = page.getByRole('link', { name: /Start with Avenize/i })
  if (await signupLinks.count() !== 1) throw new Error('Expected one primary Start with Avenize CTA')
  if (await signupLinks.first().getAttribute('href') !== '/signup') {
    throw new Error('Primary signup CTA must target /signup')
  }

  const signInLinks = page.getByRole('link', { name: /Sign in/i })
  if (await signInLinks.count() < 1) throw new Error('Expected a sign-in route for returning users')
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
