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

const brandLockup = `<a class="brand site-brand" href="/" aria-label="Avenize home"><picture class="site-brand-art"><source media="(prefers-color-scheme: dark)" srcset="/brand/avenize-mark.svg"><img class="site-brand-mark" src="/brand/avenize-mark-mono.svg" alt="" width="36" height="36"></picture><span class="site-brand-copy"><span class="site-brand-wordmark">avenize</span><small>Business, in sync.</small></span></a>`
const header = `<header class="nav site-header"><div class="wrap navin">${brandLockup}<button class="site-nav-toggle" type="button" aria-label="Open navigation" aria-controls="site-primary-navigation" aria-expanded="false"><span aria-hidden="true">☰</span></button><nav id="site-primary-navigation" class="navlinks site-navlinks" aria-label="Main navigation"><a href="/features/crm">Platform</a><a href="/features/projects">How it works</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/answers">Answers</a><a href="/login">Sign in</a><a class="button site-header-cta" href="/signup">Get started</a></nav></div></header>`
const footer = `<footer class="site-footer"><div class="wrap site-footer-inner">${brandLockup}<p>One connected place for customers, money, people and work.</p><nav aria-label="Footer navigation"><a href="/features/crm">Platform</a><a href="/features/people">People</a><a href="/features/finance">Finance</a><a href="/features/projects">Projects</a><a href="/pricing">Pricing</a><a href="/security">Security</a><a href="/privacy">Privacy</a><a href="/terms">Terms</a></nav><small>© 2026 Avenize · Business, in sync.</small></div></footer>`

let changed = 0
const failures = []
for (const file of pages) {
  let html = await readFile(file, 'utf8')
  if (!/<html[^>]*\blang=/i.test(html)) html = html.replace(/<html\b/i, '<html lang="en"')
  if (!/<meta[^>]+name=["']viewport["']/i.test(html)) {
    html = html.replace(/<head([^>]*)>/i, '<head$1><meta name="viewport" content="width=device-width, initial-scale=1">')
  }
  if (!/<link[^>]+href=["']\/discovery\.css["']/i.test(html)) {
    html = html.replace(/<\/head>/i, '<link rel="stylesheet" href="/discovery.css"></head>')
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
  if (/<footer\b[\s\S]*?<\/footer>/i.test(html)) {
    html = html.replace(/<footer\b[\s\S]*?<\/footer>/i, footer)
  } else if (/<\/body>/i.test(html)) {
    html = html.replace(/<\/body>/i, `${footer}</body>`)
  } else {
    failures.push(`${file}: missing body close for shared footer`)
    continue
  }
  if (!/src=["']\/marketing\/homepage\.js["']/.test(html)) {
    html = html.replace(/<\/body>/i, '<script src="/marketing/homepage.js" defer></script></body>')
  }
  if (!/<header class="nav site-header">/.test(html) || !/<footer class="site-footer">/.test(html) || !/href=["']\/discovery\.css["']/.test(html) || !/class="site-nav-toggle"/.test(html) || !/id="site-primary-navigation"/.test(html) || !/src=["']\/marketing\/homepage\.js["']/.test(html)) {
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
console.log('PASS: v5 master lockup, accessible navigation, footer, viewport, language and stylesheet are present on every static marketing route.')
