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

  // Assert the current canonical React landing page, not the retired static
  // marketing shell or its former onboarding modal.
  await page.getByRole('heading', { name: /Your business is connected\.\s*Now make it clear\./i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) {
    throw new Error('Expected a canonical pricing link on the landing page')
  }
  if (await page.getByRole('link', { name: /start with avenize/i }).count() < 1) {
    throw new Error('Expected the primary Start with Avenize signup CTA')
  }

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.getByRole('link', { name: /start with avenize/i }).first().click()
  await page.waitForURL(/\\/signup(?:\\?|$)/)

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\\n${blockingErrors.join('\\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} catch (error) {
  if (consoleErrors.length) console.error('Browser console errors:', consoleErrors)
  if (pageErrors.length) console.error('Browser page errors:', pageErrors)
  throw error
} finally {
  await browser.close()
}
