#!/usr/bin/env node
/**
 * Normalize the static public marketing pages to one navigable shell.
 * Vite copies these files from public/ to dist/ without React rendering them;
 * this runs after build so each Cloudflare-served HTML route has the same
 * navigation, footer, viewport, language, and shared design stylesheet.
 */
import { readdir, readFile, writeFile, copyFile, mkdir } from 'node:fs/promises'
import path from 'node:path'

// Share the pinned Fontsource package with standalone HTML pages. Unlike
// React, these pages do not import Vite's compiled font CSS at runtime.
const fontDir = 'node_modules/@fontsource-variable/hanken-grotesk/files'
const fileName = 'hanken-grotesk-latin-wght-normal.woff2'
const fontFiles = await readdir(fontDir).catch(() => [])
if (!fontFiles.includes(fileName)) {
  console.error('FAIL marketing font: pinned Hanken Grotesk Latin variable file not found')
  process.exit(1)
}
await mkdir('dist/fonts', { recursive: true })
await copyFile(path.join(fontDir, fileName), path.join('dist/fonts', fileName))

const roots = [
  'dist/pricing',
  'dist/security',
  'dist/features',
  'dist/answers',
  'dist/alternatives',
  'dist/compare',
  'dist/resources',
]
const pages = []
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

const header = `<header class="nav site-header av-marketing-header">
<a class="av-marketing-skip" href="#main-content">Skip to content</a>
<div class="wrap navin">
<a class="brand site-brand" href="/" aria-label="Avenize home"><img src="/logo.svg" width="38" height="38" alt="" aria-hidden="true"><span>AVENIZE<small>BUSINESS OPERATING SYSTEM</small></span></a>
<nav class="navlinks site-navlinks" aria-label="Main navigation">
<a href="/features/crm">Platform</a><a href="/features/projects">How it works</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/login">Sign in</a><a class="button site-header-cta" href="/signup">Create workspace <span aria-hidden="true">↗</span></a>
</nav>
<details class="av-marketing-menu"><summary>Menu</summary><nav aria-label="Mobile navigation"><a href="/features/crm">Platform</a><a href="/features/projects">How it works</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/login">Sign in</a><a class="button" href="/signup">Create workspace</a></nav></details>
</div></header>`
const footer = `<footer class="site-footer av-marketing-footer"><div class="wrap site-footer-inner">
<a class="brand site-brand" href="/" aria-label="Avenize home"><img src="/logo.svg" width="38" height="38" alt="" aria-hidden="true"><span>AVENIZE<small>BUSINESS OPERATING SYSTEM</small></span></a>
<p>One connected place for customers, money, people and work.</p>
<nav aria-label="Footer navigation"><a href="/features/crm">CRM</a><a href="/features/people">People</a><a href="/features/finance">Finance</a><a href="/features/projects">Projects</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/privacy">Privacy</a><a href="/terms">Terms</a></nav>
<small>© ${new Date().getFullYear()} Avenize. The Business Operating System.</small>
</div></footer>`

const campaignCTA = `<section class="av-campaign-cta" aria-labelledby="av-campaign-cta-title">
<div class="wrap av-campaign-cta-inner"><div>
<p class="av-campaign-eyebrow">A CONNECTED BUSINESS, NOT ANOTHER SILO</p>
<h2 id="av-campaign-cta-title">See the work. See the context. Move forward.</h2>
<p>Bring your customers, finances, people and projects into one workspace designed for real teams.</p>
</div><div class="av-campaign-actions"><a class="button av-campaign-primary" href="/signup">Create workspace <span aria-hidden="true">↗</span></a><a class="av-campaign-secondary" href="/features/crm">Explore the platform</a></div>
</div></section>`

let changed = 0
const failures = []
for (const file of pages) {
  let html = await readFile(file, 'utf8')
  if (!/<html[^>]*\blang=/i.test(html)) html = html.replace(/<html\b/i, '<html lang="en"')
  if (!/<meta[^>]+name=["']viewport["']/i.test(html)) {
    html = html.replace(/<head([^>]*)>/i, '<head$1><meta name="viewport" content="width=device-width, initial-scale=1">')
  }
  if (!/<link[^>]+rel=["']icon["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<link rel="icon" href="/favicon.svg" type="image/svg+xml"></head>')
  }
  if (!/<meta[^>]+name=["']theme-color["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<meta name="theme-color" content="#0B0F0D"></head>')
  }
  if (!/<link[^>]+href=["']\/discovery\.css["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/discovery.css"></head>')
  }
  if (!/<link[^>]+href=["']\/marketing-experience\.css["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/marketing-experience.css"></head>')
  }
  if (!/<main[^>]*\bid=/i.test(html) && /<main\b/i.test(html)) {
    html = html.replace(/<main\b/i, '<main id="main-content"')
  } else if (/<main\b/i.test(html) && !/id=["']main-content["']/.test(html)) {
    // Preserve existing main IDs and deep links; add a separate skip target.
    html = html.replace(/<main\b/i, '<span id="main-content" tabindex="-1"></span><main')
  }
  if (!/<body[^>]*\bclass=/i.test(html)) {
    html = html.replace(/<body\b/i, '<body class="av-static-marketing"')
  }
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
  if (!html.includes('class="av-campaign-cta"')) {
    if (!/<\/main>/i.test(html)) { failures.push(`${file}: missing </main> for conversion section`); continue }
    html = html.replace(/<\/main>/i, `${campaignCTA}</main>`)
  }
  if (/<footer\b[\s\S]*?<\/footer>/i.test(html)) {
    html = html.replace(/<footer\b[\s\S]*?<\/footer>/i, footer)
  } else if (/<\/body>/i.test(html)) {
    html = html.replace(/<\/body>/i, `${footer}</body>`)
  } else {
    failures.push(`${file}: missing body close for shared footer`)
    continue
  }
  if (!html.includes('class="nav site-header av-marketing-header"') || !html.includes('class="site-footer av-marketing-footer"') || !html.includes('href="/marketing-experience.css"') || !html.includes('id="main-content"')) {
    failures.push(`${file}: shared shell contract was not satisfied`)
    continue
  }
  await writeFile(file, html)
  changed++
}
if (pages.length < 25) failures.push(`Expected at least 25 static marketing pages, found ${pages.length}`)
for (const file of failures) console.error(`FAIL ${file}`)
console.log(`Static marketing shell: normalized ${changed}/${pages.length} pages`)
if (failures.length) process.exit(1)
console.log('PASS: shared navigation, footer, viewport, language and stylesheet are present on every static marketing route.')
