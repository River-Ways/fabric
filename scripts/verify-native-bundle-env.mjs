#!/usr/bin/env node
/**
 * Fail the native build when the web bundle it is about to embed cannot reach a
 * real Supabase project.
 *
 * Vite inlines import.meta.env at build time. If VITE_SUPABASE_URL /
 * VITE_SUPABASE_ANON_KEY are missing, src/lib/supabase.ts falls back to
 * https://placeholder.supabase.co — the build still succeeds and the resulting
 * APK/iOS app launches, signs nobody in, and reports nothing useful. Catching it
 * here turns a silent dead artifact into a build failure.
 *
 * Run after `npm run build`, before `npx cap sync`.
 */
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'

const ASSETS = 'dist/assets'
const PLACEHOLDER = 'placeholder.supabase.co'
const PROJECT_URL = /https:\/\/[a-z0-9]{15,}\.supabase\.co/g
// The publishable/anon key is designed to ship in the client bundle; RLS is the
// boundary. This checks presence, never secrecy.
const PUBLISHABLE_KEY = /sb_(?:publishable|anon)_[A-Za-z0-9_-]{10,}/

function walk(dir) {
  const out = []
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry)
    if (statSync(full).isDirectory()) out.push(...walk(full))
    else if (full.endsWith('.js')) out.push(full)
  }
  return out
}

let files
try {
  files = walk(ASSETS)
} catch {
  console.error(`FAIL: ${ASSETS} not found — run this after \`npm run build\`.`)
  process.exit(1)
}
if (files.length === 0) {
  console.error(`FAIL: no JavaScript bundles found under ${ASSETS}.`)
  process.exit(1)
}

const projectUrls = new Set()
let sawKey = false
let placeholderRefs = 0

for (const file of files) {
  const code = readFileSync(file, 'utf8')
  for (const match of code.match(PROJECT_URL) ?? []) projectUrls.add(match)
  if (PUBLISHABLE_KEY.test(code)) sawKey = true
  placeholderRefs += code.split(PLACEHOLDER).length - 1
}

const problems = []
if (projectUrls.size === 0) {
  problems.push(
    `no Supabase project URL found — VITE_SUPABASE_URL was not set at build time ` +
      `(the app would embed the ${PLACEHOLDER} fallback)`
  )
}
if (projectUrls.size > 1) {
  problems.push(`multiple Supabase project URLs embedded: ${[...projectUrls].join(', ')}`)
}
if (!sawKey) {
  problems.push('no publishable/anon key found — VITE_SUPABASE_ANON_KEY was not set at build time')
}

console.log(`native bundle env check: ${files.length} JS files`)
console.log(`  project URLs: ${projectUrls.size ? [...projectUrls].join(', ') : '(none)'}`)
console.log(`  publishable key present: ${sawKey}`)
console.log(`  placeholder fallback references: ${placeholderRefs}`)

if (problems.length > 0) {
  console.error('\nFAIL: this artifact could not connect to Supabase:')
  for (const problem of problems) console.error(`  - ${problem}`)
  console.error('\nSet VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY for the build step.')
  process.exit(1)
}

console.log('\nOK: the native artifact carries a real Supabase project configuration.')