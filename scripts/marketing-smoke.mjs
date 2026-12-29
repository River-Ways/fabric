import { chromium } from '@playwright/test'
import { mkdir } from 'node:fs/promises'

const baseUrl = process.env.MARKETING_URL || 'http://127.0.0.1:4173/marketing/'
const browser = await chromium.launch({ headless: true })
const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } })
const consoleErrors = []
const pageErrors = []
const fontResponses = []
await mkdir('artifacts/perf', { recursive: true })
page.on('console', (message) => { if (message.type() === 'error') consoleErrors.push(message.text()) })
page.on('pageerror', (error) => pageErrors.push(error.message))
page.on('response', (response) => {
  if (response.url().includes('/fonts/')) fontResponses.push({ status: response.status(), url: response.url() })
})

const staticSeoPaths = [
  '/alternatives/',
  '/alternatives/asana/',
  '/alternatives/clickup/',
  '/alternatives/monday/',
  '/alternatives/odoo/',
  '/alternatives/salesforce/',
  '/alternatives/hubspot/',
  '/alternatives/zoho/',
  '/compare/',
  '/compare/avenize-vs-asana/',
  '/compare/avenize-vs-clickup/',
  '/compare/avenize-vs-monday/',
  '/compare/avenize-vs-odoo/',
  '/compare/avenize-vs-salesforce/',
  '/compare/avenize-vs-hubspot/',
  '/compare/avenize-vs-zoho/',
  '/features/crm/',
  '/features/finance/',
  '/features/inventory/',
  '/features/accounting/',
  '/features/people/',
  '/features/projects/',
  '/features/tasks/',
  '/features/automations/',
  '/answers/',
  '/answers/what-is-avenize/',
  '/answers/who-is-avenize-for/',
  '/answers/avenize-security/',
  '/answers/avenize-vs-crm/',
  '/answers/business-operating-system/',
  '/answers/multi-subsidiary/',
  '/answers/replace-multiple-business-apps/',
]

try {
  const homeResponse = await page.goto(baseUrl, { waitUntil: 'domcontentloaded' })
  if (!homeResponse || !homeResponse.ok()) throw new Error(`Marketing homepage returned ${homeResponse?.status() ?? 'no response'}`)
  await page.evaluate(() => document.fonts.ready)

  await page.getByRole('heading', { name: /Run your business\.\s*Not five different systems\./i }).waitFor()
  if (await page.locator('main section').count() !== 7) throw new Error('Marketing homepage must render its seven planned sections')
  if (await page.locator('h1').count() !== 1) throw new Error('Marketing homepage must have exactly one H1')
  if (await page.locator('details').count() !== 5) throw new Error('Marketing homepage must render five visible FAQ entries')

  const canonical = await page.locator('link[rel="canonical"]').getAttribute('href')
  if (canonical !== 'https://avenize.com/') throw new Error(`Unexpected marketing canonical: ${canonical}`)
  const pricingLink = page.getByRole('link', { name: /pricing/i }).first()
  if (await pricingLink.getAttribute('href') !== '/pricing') throw new Error('Pricing navigation must lead to /pricing')
  const signupLink = page.locator('a.home-primary').first()
  if (await signupLink.getAttribute('href') !== '/signup') throw new Error('Primary marketing CTA must lead directly to /signup')
  const securityLink = page.getByRole('link', { name: /security/i }).first()
  if (await securityLink.getAttribute('href') !== '/answers/avenize-security') throw new Error('Security navigation must target the public Security overview')

  const relationshipNode = page.locator('.relationship-node').first()
  await relationshipNode.click()
  if (!(await page.locator('#insight-title').textContent())?.trim()) throw new Error('Relationship explainer interaction did not update its content')
  await page.screenshot({ path: 'artifacts/perf/marketing-home.png', fullPage: true })

  const origin = new URL(baseUrl).origin
  const pageResults = []
  for (const path of staticSeoPaths) {
    const response = await page.goto(new URL(path, origin).toString(), { waitUntil: 'domcontentloaded' })
    if (!response || !response.ok()) throw new Error(`SEO page ${path} returned ${response?.status() ?? 'no response'}`)
    const title = await page.title()
    const description = await page.locator('meta[name="description"]').getAttribute('content') || ''
    const pageCanonical = await page.locator('link[rel="canonical"]').getAttribute('href')
    const h1Count = await page.locator('h1').count()
    const visibleWords = (await page.locator('body').innerText()).trim().split(/\s+/).filter(Boolean).length
    if (!title || title.length > 60) throw new Error(`SEO page ${path} has an empty or overlong title (${title.length})`)
    if (description.length < 120 || description.length > 160) throw new Error(`SEO page ${path} description length is ${description.length}, expected 120–160`)
    if (h1Count !== 1) throw new Error(`SEO page ${path} must render exactly one H1; found ${h1Count}`)
    const canonicalPath = path === '/' ? '/' : path.replace(/\/$/, '')
    if (pageCanonical !== `https://avenize.com${canonicalPath}`) throw new Error(`SEO page ${path} has unexpected canonical ${pageCanonical}`)
    if (visibleWords < 200) throw new Error(`SEO page ${path} appears thin after rendering (${visibleWords} visible words)`)
    pageResults.push({ path, titleLength: title.length, descriptionLength: description.length, visibleWords })
  }

  await page.evaluate(() => document.fonts.ready)
  if (!fontResponses.some((item) => item.status === 200)) throw new Error('No self-hosted v4 font asset loaded successfully')
  const blockingErrors = [...consoleErrors, ...pageErrors].filter((message) => !/favicon|ERR_BLOCKED_BY_CLIENT/i.test(message))
  if (blockingErrors.length) throw new Error(`Marketing/SEO smoke found runtime errors:\n${blockingErrors.join('\n')}`)

  console.log(`Marketing smoke passed for ${baseUrl}`)
  if (pageResults.length !== 32) throw new Error(`Expected 32 static SEO pages; checked ${pageResults.length}`)
  console.log(`Rendered SEO contract passed for ${pageResults.length} static pages.`)
  console.log(`Self-hosted font assets loaded: ${fontResponses.filter((item) => item.status === 200).length}.`)
} finally {
  await browser.close()
}
