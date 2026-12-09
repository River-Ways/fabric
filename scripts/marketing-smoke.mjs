import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => {
  if (message.type() === 'error') consoleErrors.push(message.text())
})
page.on('pageerror', (error) => pageErrors.push(error.message))

try {
  const response = await page.goto(baseUrl, { waitUntil: 'domcontentloaded' })
  if (!response || !response.ok()) {
    throw new Error(`Marketing page returned ${response?.status() ?? 'no response'}`)
  }

  const hero = page.locator('h1.av-home-title')
  await hero.waitFor({ state: 'visible' })
  const heroText = (await hero.innerText()).replace(/\s+/g, ' ')
  if (!/Your business is connected\. Now make it clear\./i.test(heroText)) {
    throw new Error(`Unexpected marketing hero: ${heroText}`)
  }

  for (const section of ['#why', '#business', '#experience']) {
    await page.locator(section).waitFor({ state: 'attached' })
  }

  const pricingLink = page.getByRole('link', { name: /^Pricing$/i }).first()
  if (await pricingLink.count() < 1) throw new Error('Expected a Pricing navigation link')
  await pricingLink.click()
  await page.waitForURL(/\/pricing(?:\/|$|\?)/)
  await page.goBack()
  await page.locator('h1.av-home-title').waitFor({ state: 'visible' })

  const signupLink = page.getByRole('link', { name: /Start with Avenize/i }).first()
  if (await signupLink.count() < 1) throw new Error('Expected the canonical Start with Avenize CTA')
  await signupLink.click()
  await page.waitForURL(/\/signup(?:\/|$|\?)/)
  await page.screenshot({ path: 'artifacts/perf/marketing-signup-handoff.png', fullPage: true })

  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) {
    throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  }
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally {
  await browser.close()
}
