import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/marketing/index.html'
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

  // The production marketing surface is the static public/marketing shell,
  // not the React app's legacy onboarding wizard. Assert its actual contract.
  await page.getByRole('heading', { name: /Run your business\. Not five different systems\./i }).waitFor()
  await page.locator('#relationship-map').waitFor()
  await page.getByRole('link', { name: /pricing/i }).first().waitFor()
  await page.getByRole('link', { name: /get started/i }).first().waitFor()

  const signupLinks = page.getByRole('link', { name: /get started/i })
  if (await signupLinks.count() < 1) throw new Error('Expected a signup CTA on the marketing page')
  const signupHref = await signupLinks.first().getAttribute('href')
  if (signupHref !== '/signup') throw new Error(`Expected signup CTA to target /signup, received ${signupHref}`)

  const pricingLinks = page.getByRole('link', { name: /pricing/i })
  if (await pricingLinks.count() < 1) throw new Error('Expected a pricing link on the marketing page')
  const pricingHref = await pricingLinks.first().getAttribute('href')
  if (pricingHref !== '/pricing') throw new Error(`Expected pricing link to target /pricing, received ${pricingHref}`)

  await page.getByRole('dialog', { name: /Choose how Avenize uses optional cookies/i }).waitFor()
  await page.getByRole('button', { name: /Accept all/i }).waitFor()
  await page.getByRole('button', { name: /Reject optional/i }).waitFor()
  await page.getByRole('button', { name: /Manage choices/i }).waitFor()

  const consentContract = await page.evaluate(() => {
    const entries = (window.dataLayer || []).map((entry) => Array.from(entry))
    const defaultConsent = entries.find((entry) => entry[0] === 'consent' && entry[1] === 'default')
    return {
      defaultAnalyticsDenied: defaultConsent?.[2]?.analytics_storage === 'denied',
      defaultAdvertisingDenied: defaultConsent?.[2]?.ad_storage === 'denied',
      externalGoogleTagLoaded: Boolean(document.querySelector('script[data-avenize-marketing-gtag]')),
      measurementIdPresent: document.documentElement.innerHTML.includes('G-2P8RL1T60E'),
    }
  })
  if (!consentContract.defaultAnalyticsDenied || !consentContract.defaultAdvertisingDenied) {
    throw new Error('Marketing consent defaults must deny analytics and advertising before opt-in')
  }
  if (consentContract.externalGoogleTagLoaded) throw new Error('Google tag loaded before analytics consent')
  if (!consentContract.measurementIdPresent) throw new Error('Marketing GA4 measurement ID is missing')

  const inlineExecutableScripts = await page.locator('script:not([src]):not([type="application/ld+json"])').count()
  if (inlineExecutableScripts) throw new Error('Marketing page must not contain inline executable scripts under the production CSP')

  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing smoke found runtime errors:\n${blockingErrors.join('\n')}`)
  console.log(`Marketing smoke passed for canonical static marketing shell at ${baseUrl}`)
} finally {
  await browser.close()
}
