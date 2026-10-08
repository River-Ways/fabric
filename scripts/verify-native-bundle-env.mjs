#!/usr/bin/env node
/**
 * Fail the native build when the web bundle it is about to embed cannot reach a
 * real Supabase project.
 *
 * Vite inlines `import.meta.env` at build time. If VITE_SUPABASE_URL /
 * VITE_SUPABASE_ANON_KEY are missing, src/lib/supabase.ts falls back to
 * https://placeholder.supabase.co — the build still succeeds and the resulting
 * APK/iOS app launches, signs nobody in, and reports nothing useful. Catching it
 * here turns a silent dead artifact into a build failure.
 *
 * The detection is shared with the Cloudflare deploy gate
 * (scripts/verify-cloudflare-build.mjs) so the two paths cannot drift.
 *
 * Run after `npm run build`, before `npx cap sync`.
 */
import { inspectBundle, bundleProblems, PLACEHOLDER } from './lib/bundle-env.mjs'

const ASSETS = 'dist/assets'

const bundle = inspectBundle(ASSETS)
if (!bundle.ok) {
  if (bundle.reason.startsWith('missing:')) {
    console.error(`FAIL: ${ASSETS} not found — run this after \`npm run build\`.`)
  } else {
    console.error(`FAIL: no JavaScript bundles found under ${ASSETS}.`)
  }
  process.exit(1)
}

console.log(`native bundle env check: ${bundle.files.length} JS files`)
console.log(`  project URLs: ${bundle.projectUrls.length ? bundle.projectUrls.join(', ') : '(none)'}`)
console.log(`  publishable key present: ${bundle.sawKey}`)
console.log(`  placeholder fallback references: ${bundle.placeholderRefs}`)

const problems = bundleProblems(bundle)
if (problems.length > 0) {
  console.error('\nFAIL: this artifact could not connect to Supabase:')
  for (const problem of problems) console.error(`  - ${problem}`)
  console.error('\nSet VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY for the build step.')
  process.exit(1)
}

if (bundle.placeholderRefs > 0) {
  console.error(
    `\nFAIL: the bundle still references the ${PLACEHOLDER} fallback ${bundle.placeholderRefs} time(s).`
  )
  process.exit(1)
}

console.log('\nOK: the native artifact carries a real Supabase project configuration.')
