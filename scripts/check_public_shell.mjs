#!/usr/bin/env node
/**
 * Guard the public-site design cohesion.
 *
 * The public marketing pages are pre-rendered static HTML that cannot import
 * the app's bundled stylesheet, so they are the easiest place for a second,
 * divergent design system to appear. This check fails if:
 *   1. a public page is missing the shared header or footer, or
 *   2. the public stylesheet stops consuming the Avenize brand tokens, or
 *   3. the public stylesheet reintroduces a foreign typeface/palette.
 *
 * It mirrors the intent of scripts/check_design_constitution.py for the part
 * of the product that gate cannot see.
 */
import { readFileSync, readdirSync, statSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()
const failures = []

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) walk(full, out)
    else if (entry === 'index.html') out.push(full)
  }
  return out
}

const pages = walk(join(root, 'public'))
for (const page of pages) {
  const html = readFileSync(page, 'utf8')
  const rel = page.slice(root.length + 1)
  if (!/class="nav"/.test(html)) failures.push(`${rel}: missing shared header`)
  if (!/class="footer"/.test(html)) failures.push(`${rel}: missing shared footer`)
  if (!/href="\/signup"/.test(html)) failures.push(`${rel}: missing a /signup call to action`)
}

const css = readFileSync(join(root, 'public/discovery.css'), 'utf8')
for (const token of ['--av-primary', '--av-surface', '--av-text', '--av-font-sans']) {
  if (!css.includes(token)) failures.push(`public/discovery.css: missing brand token ${token}`)
}
const foreignValues = ['#172033', 'Inter,', "'Inter'", '"Inter"']
for (const foreign of foreignValues) {
  if (css.includes(foreign)) failures.push(`public/discovery.css: foreign design-system value ${foreign}`)
}

if (failures.length) {
  console.error('PUBLIC SHELL CHECK FAIL:')
  for (const f of failures) console.error(`  - ${f}`)
  process.exit(1)
}
console.log(`PUBLIC SHELL CHECK PASS: ${pages.length} public pages share one header, footer and design system`)
