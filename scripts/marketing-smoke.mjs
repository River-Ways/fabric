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
  await page.getByRole('heading', { name: /Your business is connected/i }).waitFor()
  await page.locator('#why').waitFor()
  await page.locator('#business').waitFor()
  await page.locator('#experience').waitFor()
  if (await page.getByRole('link', { name: /pricing/i }).count() < 1) throw new Error('Expected canonical /pricing navigation on the marketing page')
  await page.getByRole('button', { name: /Accept All/i }).waitFor()
  const brandAudit = await page.evaluate(() => {
    const background = (selector) => {
      const element = document.querySelector(selector)
      return element ? getComputedStyle(element).backgroundColor : null
    }
    const consentButton = [...document.querySelectorAll('button')].find(button => /Accept All/i.test(button.textContent || ''))
    return {
      surface: document.documentElement.dataset.avenizeSurface,
      primaryToken: getComputedStyle(document.documentElement).getPropertyValue('--av-primary').trim().toLowerCase(),
      navCta: background('.av-home-nav__cta'),
      heroCta: background('.av-home-primary'),
      darkSection: background('.av-home-section--dark'),
      finalPanel: background('.av-home-final__panel'),
      consentCta: consentButton ? getComputedStyle(consentButton).backgroundColor : null,
    }
  })
  const forestRgb = 'rgb(18, 55, 42)'
  if (brandAudit.surface !== 'public' || brandAudit.primaryToken !== '#12372a' ||
      [brandAudit.navCta, brandAudit.heroCta, brandAudit.darkSection, brandAudit.finalPanel, brandAudit.consentCta].some(color => color !== forestRgb)) {
    throw new Error(`Public brand tokens drifted from forest/parchment: ${JSON.stringify(brandAudit)}`)
  }
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  await page.getByRole('link', { name: /Start with Avenize/i }).first().click()
  await page.waitForURL(/\/signup(?:\?.*)?$/)
  await page.getByRole('heading', { name: /What brings you to Avenize/i }).waitFor()
  await page.getByRole('button', { name: /Set up a workspace/i }).click()
  await page.getByRole('heading', { name: /Set up your business/i }).waitFor()
  await page.getByText('avenize', { exact: true }).first().waitFor()
  await page.screenshot({ path: 'artifacts/perf/signup-screen.png', fullPage: true })
  const missingSupabaseConfig = consoleErrors.some((message) => /Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY/.test(message))
  if (missingSupabaseConfig) console.warn('NOTE: Supabase environment is not configured in this preview; auth/native readiness remains blocked and is validated separately.')
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) =>
    !/favicon/i.test(message) && !/Missing VITE_SUPABASE_URL \/ VITE_SUPABASE_ANON_KEY/.test(message)
  )
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for ${baseUrl}`)
} finally { await browser.close() }
