#!/usr/bin/env node
/**
 * Normalize the static public marketing pages to one navigable shell.
 * Vite copies these files from public/ to dist/ without React rendering them;
 * this runs after build so each Cloudflare-served HTML route has the same
 * navigation, footer, viewport, language, and shared design stylesheet.
 */
import { readdir, readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'

const roots = [
  'dist/marketing',
  'dist/pricing',
  'dist/security',
  'dist/features',
  'dist/answers',
  'dist/alternatives',
  'dist/compare',
  'dist/resources',
]
const pages = []
let changed = 0
const failures = []
const pixelId = (process.env.VITE_META_PIXEL_ID ?? process.env.META_PIXEL_ID ?? '').trim()
const requireConsentPixel = process.env.VERCEL === '1' || process.env.REQUIRE_ADS_TELEMETRY === '1'
if (requireConsentPixel && !/^\d{5,20}$/.test(pixelId)) failures.push('VITE_META_PIXEL_ID is required for consent-gated static marketing pages')
async function walk(dir) {
  let entries
  try { entries = await readdir(dir, { withFileTypes: true }) }
  catch (error) { if (error?.code === 'ENOENT') return; throw error }
  for (const entry of entries) {
    const file = path.join(dir, entry.name)
    if (entry.isDirectory()) await walk(file)
    else if (entry.isFile() && entry.name === 'index.html') pages.push(file)
  }
}
for (const root of roots) await walk(root)

const header = `<header class="nav site-header"><div class="wrap navin"><a class="brand site-brand" href="/" aria-label="avenize home">avenize</a><nav class="navlinks site-navlinks" aria-label="Main navigation"><a href="/features/crm">Platform</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/answers">Answers</a><a href="/login">Sign in</a><a class="button site-header-cta" href="/signup">Get started</a></nav></div></header>`
const footer = `<footer class="site-footer"><div class="wrap site-footer-inner"><a class="brand site-brand" href="/" aria-label="avenize home">avenize</a><p>One connected place for customers, money, people and work.</p><nav aria-label="Footer navigation"><a href="/features/crm">Platform</a><a href="/features/people">People</a><a href="/features/finance">Finance</a><a href="/features/projects">Projects</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/privacy">Privacy</a><a href="/terms">Terms</a></nav><small>© 2026 Avenize. All rights reserved.</small></div></footer>`

async function normalizeStandaloneConsent(file) {
  try {
    let html = await readFile(file, 'utf8')
    const themeColor = '<meta name="theme-color" content="#12372A">'
    if (/<meta[^>]+name=["']theme-color["']/i.test(html)) html = html.replace(/<meta[^>]+name=["']theme-color["'][^>]*>/i, themeColor)
    else html = html.replace(/<\/head>/i, `${themeColor}</head>`)
    const pixelMeta = `<meta name="meta-pixel-id" content="${pixelId}">`
    if (/<meta[^>]+name=["']meta-pixel-id["']/i.test(html)) html = html.replace(/<meta[^>]+name=["']meta-pixel-id["'][^>]*>/i, pixelMeta)
    else html = html.replace(/<\/head>/i, `${pixelMeta}</head>`)
    if (!/href=["']\/marketing-consent\.css["']/i.test(html)) html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/marketing-consent.css"></head>')
    if (!/src=["']\/marketing-consent\.js["']/i.test(html)) html = html.replace(/<\/head>/i, '<script src="/marketing-consent.js" defer></script></head>')
    if (/<script\b(?![^>]*\bsrc=)[^>]*>/i.test(html) || /<style\b/i.test(html)) failures.push(`${file}: inline script/style violates the production CSP`)
    await writeFile(file, html)
  } catch (error) {
    failures.push(`${file}: unable to apply consent controls (${error.message})`)
  }
}

for (const file of pages) {
  let html = await readFile(file, 'utf8')
  const themeColor = '<meta name="theme-color" content="#12372A">'
  if (/<meta[^>]+name=["']theme-color["']/i.test(html)) html = html.replace(/<meta[^>]+name=["']theme-color["'][^>]*>/i, themeColor)
  else html = html.replace(/<\/head>/i, `${themeColor}</head>`)
  if (!/<html[^>]*\blang=/i.test(html)) html = html.replace(/<html\b/i, '<html lang="en"')
  if (!/<meta[^>]+name=["']viewport["']/i.test(html)) {
    html = html.replace(/<head([^>]*)>/i, '<head$1><meta name="viewport" content="width=device-width, initial-scale=1">')
  }
  if (!/<link[^>]+href=["']\/discovery\.css["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/discovery.css"></head>')
  }
  const pixelMeta = `<meta name="meta-pixel-id" content="${pixelId}">`
  if (/<meta[^>]+name=["']meta-pixel-id["']/i.test(html)) html = html.replace(/<meta[^>]+name=["']meta-pixel-id["'][^>]*>/i, pixelMeta)
  else html = html.replace(/<\/head>/i, `${pixelMeta}</head>`)
  if (!/href=["']\/marketing-consent\.css["']/i.test(html)) html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/marketing-consent.css"></head>')
  if (!/src=["']\/marketing-consent\.js["']/i.test(html)) html = html.replace(/<\/head>/i, '<script src="/marketing-consent.js" defer></script></head>')
  if (/<header\b[\s\S]*?<\/header>/i.test(html)) {
    html = html.replace(/<header\b[\s\S]*?<\/header>/i, header)
  } else if (/<nav\b[\s\S]*?<\/nav>/i.test(html)) {
    html = html.replace(/<nav\b[\s\S]*?<\/nav>/i, header)
  } else if (/<main\b/i.test(html)) {
    html = html.replace(/<main\b/i, `${header}<main`)
  } else {
    failures.push(`${file}: no main landmark to anchor the shared navigation`)
    continue
  }
  if (/<footer\b[\s\S]*?<\/footer>/i.test(html)) {
    html = html.replace(/<footer\b[\s\S]*?<\/footer>/i, footer)
  } else if (/<\/body>/i.test(html)) {
    html = html.replace(/<\/body>/i, `${footer}</body>`)
  } else {
    failures.push(`${file}: missing body close for shared footer`)
    continue
  }
  if (/<script\\b(?![^>]*\\bsrc=)[^>]*>/i.test(html) || /<style\\b/i.test(html)) failures.push(`${file}: inline script/style violates the production CSP`)
  if (!/<header class="nav site-header">/.test(html) || !/<footer class="site-footer">/.test(html) || !/href=["']\/discovery\.css["']/.test(html) || !/name=["']theme-color["'] content=["']#12372A["']/.test(html) || !/name=["']meta-pixel-id["']/.test(html) || !/src=["']\/marketing-consent\.js["']/.test(html) || !/href=["']\/marketing-consent\.css["']/.test(html)) {
    failures.push(`${file}: shared shell contract was not satisfied`)
    continue
  }
  await writeFile(file, html)
  changed++
}
await normalizeStandaloneConsent('dist/download/index.html')
await normalizeStandaloneConsent('dist/delete-account.html')

if (pages.length < 25) failures.push(`Expected at least 25 static marketing pages, found ${pages.length}`)
for (const file of failures) console.error(`FAIL ${file}`)
console.log(`Static marketing shell: normalized ${changed}/${pages.length} pages`)
if (failures.length) process.exit(1)
console.log('PASS: shared navigation, footer, viewport, language and stylesheet are present on every static marketing route.')
