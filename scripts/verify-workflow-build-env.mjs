#!/usr/bin/env node
/**
 * Classifies every build invocation in .github/workflows and enforces how each
 * one is allowed to obtain its configuration.
 *
 * Why: `npm run build` now refuses to produce an artifact without Supabase
 * configuration. That guard is correct for deployable artifacts and wrong for
 * compile checks, so every invocation must declare which it is. A new workflow
 * that adds a build without classifying it fails here rather than surprising
 * everyone in CI.
 *
 *   node scripts/verify-workflow-build-env.mjs [--dir .github/workflows]
 */
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const OPT = 'VITE_ALLOW_PLACEHOLDER_SUPABASE'
const CONFIG = 'VITE_SUPABASE_URL'

// Compile checks: the artifact is never deployed, packaged, signed or promoted.
const COMPILE_ONLY = new Set([
  'ci.yml',
  'capability-foundation.yml',
  'free-self-hosted-certification.yml',
  'launch-performance.yml',
  'operationalization.yml',
  'repair-upgrade-cta.yml',
  'wire-operational-intelligence-desks.yml',
])

// Artifact producers and deployers: must build against real configuration.
const ARTIFACT = new Set([
  'cloudflare-preview.yml',
  'cloudflare-production.yml',
  'mobile-maestro-certification.yml',
  'mobile-native.yml',
  'mobile-native-build.yml',
  'mobile-signed-release.yml',
  'release-provenance.yml',
  'staging-validation.yml',
  'ux-tests.yml',
])

const BUILD = /npm run (?:build|deploy:cloudflare)\b/
const PUBLISH = /(wrangler[^\n]*deploy|cap sync|tar -czf[^\n]*dist|gh release|upload-artifact[\s\S]{0,240}?\bdist\b)/

const dirArg = process.argv.indexOf('--dir')
const dir = dirArg === -1 ? '.github/workflows' : process.argv[dirArg + 1]

const problems = []
const rows = []

for (const file of readdirSync(dir).filter((f) => f.endsWith('.yml') || f.endsWith('.yaml')).sort()) {
  const text = readFileSync(join(dir, file), 'utf8')
  if (!BUILD.test(text)) continue

  const purpose = COMPILE_ONLY.has(file) ? 'compile-only' : ARTIFACT.has(file) ? 'artifact' : null
  if (!purpose) {
    problems.push(`${file}: build invocation is not classified (add it to COMPILE_ONLY or ARTIFACT)`)
    rows.push([file, 'UNCLASSIFIED', 'fail'])
    continue
  }

  if (purpose === 'compile-only') {
    if (!text.includes(OPT)) problems.push(`${file}: compile-only build lacks ${OPT}`)
    if (PUBLISH.test(text)) problems.push(`${file}: compile-only workflow publishes/packages/signs an artifact`)
    rows.push([file, purpose, problems.some((p) => p.startsWith(file)) ? 'fail' : 'ok'])
  } else {
    if (!text.includes(CONFIG)) problems.push(`${file}: artifact build lacks ${CONFIG}`)
    if (text.includes(OPT)) problems.push(`${file}: artifact build must not use ${OPT}`)
    rows.push([file, purpose, problems.some((p) => p.startsWith(file)) ? 'fail' : 'ok'])
  }
}

const width = Math.max(...rows.map((r) => r[0].length), 10)
for (const [file, purpose, status] of rows) {
  console.log(`  ${status === 'ok' ? 'ok  ' : 'FAIL'} ${file.padEnd(width)}  ${purpose}`)
}

if (problems.length) {
  console.error(`\n${problems.length} problem(s):`)
  for (const p of problems) console.error(`  - ${p}`)
  process.exit(1)
}
console.log(`\n${rows.length} build invocation(s) classified and consistent.`)
