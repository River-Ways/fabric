#!/usr/bin/env node
/**
 * Guard: the public site and the app must share ONE design language.
 *
 * The public marketing pages cannot import the app's bundled stylesheet, so
 * public/discovery.css mirrors the token contract by hand. That is exactly how
 * the site and the app drifted into two designs before. This check fails when
 * a core brand value (primary, text, surface, border, font) diverges between
 * src/styles/avenize-brand.css and public/discovery.css.
 *
 * Only the tokens both surfaces must agree on are compared. Semantic colours
 * that intentionally differ in shade (success/warning/danger for AA contrast
 * on marketing tint backgrounds) are not compared here.
 */
import { readFileSync } from 'node:fs'

const app = [
  readFileSync('src/styles/avenize-brand.css', 'utf8'),
  readFileSync('src/styles/avenize-design-constitution.css', 'utf8'),
].join('\n')
const pub = readFileSync('public/discovery.css', 'utf8')

/** Resolve --av-x in a stylesheet, following one level of var() indirection. */
function resolve(css, name, seen = new Set()) {
  const m = css.match(new RegExp(`${name}\\s*:\\s*([^;]+);`))
  if (!m) return null
  const value = m[1].trim()
  const ref = value.match(/^var\((--[\w-]+)\)$/)
  if (ref && !seen.has(ref[1])) {
    seen.add(ref[1])
    return resolve(css, ref[1], seen) ?? value
  }
  return value
}

const mustMatch = [
  '--av-primary',
  '--av-text',
  '--av-surface',
  '--av-border',
]

const failures = []
for (const token of mustMatch) {
  const a = resolve(app, token)
  const b = resolve(pub, token)
  if (!a || !b) {
    failures.push(`${token}: missing (app=${a ?? 'absent'}, public=${b ?? 'absent'})`)
  } else if (a.toLowerCase() !== b.toLowerCase()) {
    failures.push(`${token}: app ${a} != public ${b}`)
  }
}

// The public site must not reintroduce a foreign typeface.
for (const font of ['Geist', 'Inter']) {
  if (new RegExp(`['"]?${font}['"]?\\s*,`).test(pub)) {
    failures.push(`public/discovery.css declares a foreign typeface: ${font}`)
  }
}

if (failures.length) {
  console.error('DESIGN TOKEN PARITY FAIL:')
  for (const f of failures) console.error(`  - ${f}`)
  process.exit(1)
}
console.log(`DESIGN TOKEN PARITY PASS: app and public site share ${mustMatch.length} core brand tokens`)
