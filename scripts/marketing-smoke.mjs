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

  // Exercise the actual React LandingCanonical page served by Vite Preview.
  // The old assertions targeted a retired static marketing shell.
  const hero = page.locator('.av-home-title')
  await hero.waitFor({ state: 'visible' })
  const headline = (await hero.innerText()).replace(/\s+/g, ' ').trim()
  if (!/Your business is connected\. Now make it clear\./i.test(headline)) {
    throw new Error(`Unexpected canonical homepage headline: ${headline}`)
  }

  await page.locator('.av-home-hero').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  await page.locator('.av-module-grid').waitFor()
  await page.locator('.av-home-final').waitFor()

  for (const href of ['/pricing', '/signup', '/login']) {
    if (await page.locator(`a[href="${href}"]`).count() < 1) {
      throw new Error(`Expected canonical marketing link to ${href}`)
    }
  }

  const workNode = page.locator('button.av-map-node--work')
  await workNode.scrollIntoViewIfNeeded()
  await workNode.click()
  if (await workNode.getAttribute('aria-pressed') !== 'true') {
    throw new Error('Business map did not update its selected Work node')
  }
  await page.locator('.av-map-insight').getByText('Projects reveal their dependencies.').waitFor()

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
