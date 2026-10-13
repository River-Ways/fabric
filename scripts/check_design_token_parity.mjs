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

// The runtime app also writes brand tokens onto :root from BrandingContext's
// DEFAULT_BRANDING (a business with no custom branding). Unlike the static CSS,
// that path is invisible to the token scan above — which is how the public
// auth pages rendered a different primary (#064A8F) than the marketing site
// (#0B1F44) all along. Compare the runtime defaults to the same contract.
const branding = readFileSync('src/lib/BrandingContext.tsx', 'utf8')
const defaultBlock = branding.match(/const DEFAULT_BRANDING[\s\S]*?\n\}/)?.[0] ?? ''

function hexToRgb(hex) {
  const m = hex.replace('#', '').match(/^([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i)
  if (!m) return null
  return `rgb(${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)})`
}

// normalise both hex and rgb() forms to rgb(r, g, b) for comparison
function normaliseColor(v) {
  if (!v) return null
  const t = v.trim().toLowerCase()
  if (t.startsWith('#')) return hexToRgb(t)
  const m = t.match(/^rgba?\((\d+),\s*(\d+),\s*(\d+)/)
  return m ? `rgb(${+m[1]}, ${+m[2]}, ${+m[3]})` : t
}

const runtimeTokens = [
  ['primary_color', '--av-primary'],
  ['accent_color', '--av-accent'],
  ['text_color', '--av-text'],
]
for (const [prop, token] of runtimeTokens) {
  const runtime = defaultBlock.match(new RegExp(`${prop}\\s*:\\s*'([^']+)'`))?.[1]
  // --av-accent lives in the app stylesheet chain; the others in --av-* above.
  const canonical = resolve(app, token)
  if (!runtime) {
    failures.push(`BrandingContext DEFAULT_BRANDING.${prop}: missing`)
    continue
  }
  if (!canonical) {
    failures.push(`${token}: missing in app stylesheet (runtime default is ${runtime})`)
    continue
  }
  const a = normaliseColor(runtime)
  const b = normaliseColor(canonical)
  if (a !== b) {
    failures.push(`BrandingContext DEFAULT_BRANDING.${prop} ${runtime} != app ${token} ${canonical}`)
  }
}

if (failures.length) {
  console.error('DESIGN TOKEN PARITY FAIL:')
  for (const f of failures) console.error(`  - ${f}`)
  process.exit(1)
}
console.log(`DESIGN TOKEN PARITY PASS: app and public site share ${mustMatch.length} core brand tokens (+${runtimeTokens.length} runtime branding defaults)`)
