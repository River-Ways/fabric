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

  // Assert the current canonical marketing experience rather than a retired
  // homepage's old "You built the business" copy and removed section IDs.
  await page.getByRole('heading', { name: /Run your business\.? Not five different systems\.?/i }).waitFor()
  await page.locator('.home-modules').waitFor()
  await page.locator('#relationship-map').waitFor()
  await page.locator('.home-faq').waitFor()

  for (const href of ['/pricing', '/signup', '/security', '/features/crm', '/features/finance']) {
    if (await page.locator(`a[href="${href}"]`).count() < 1) {
      throw new Error(`Expected canonical marketing link to ${href}`)
    }
  }

  const workNode = page.getByRole('button', { name: /WORK Projects & tasks/i })
  await workNode.click()
  if (await workNode.getAttribute('aria-pressed') !== 'true') {
    throw new Error('Relationship map did not update its selected state for keyboard/pointer activation')
  }
  await page.getByText('Projects reveal their dependencies.').waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
