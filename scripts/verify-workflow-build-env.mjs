#!/usr/bin/env node
/**
 * Classifies every build invocation in .github/workflows and enforces, PER STEP,
 * how that invocation may obtain its Supabase configuration.
 *
 * File-level checking was the defect this replaces: a workflow passed if the
 * opt-in appeared anywhere in the file, even on a different step from the one
 * that builds. Environment is now resolved for each invocation from
 * workflow -> job -> step, and `with.script` is inspected because actions such
 * as the Android emulator run the build inside their script input.
 *
 *   node scripts/verify-workflow-build-env.mjs [--dir .github/workflows]
 */
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { load as loadYaml } from 'js-yaml'

const OPT = 'VITE_ALLOW_PLACEHOLDER_SUPABASE'
const CONFIG = 'VITE_SUPABASE_URL'

// Compile checks: the artifact is never deployed, packaged, signed or promoted.
const COMPILE_ONLY = new Set([
  'capability-foundation.yml',
  'ci.yml',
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
  'mobile-native-build.yml',
  'mobile-native.yml',
  'mobile-signed-release.yml',
  'release-provenance.yml',
  'staging-validation.yml',
  'ux-tests.yml',
])

const BUILD = /npm run (?:build|deploy:cloudflare)\b/
const PUBLISH = /(wrangler[^\n]*deploy|cap sync|tar -czf[^\n]*dist|gh release|upload-artifact[\s\S]{0,240}?\bdist\b)/

export function invocationsIn(text) {
  const doc = loadYaml(text) || {}
  const workflowEnv = doc.env || {}
  const found = []
  for (const [jobName, job] of Object.entries(doc.jobs || {})) {
    const jobEnv = job.env || {}
    const steps = Array.isArray(job.steps) ? job.steps : []
    steps.forEach((step, index) => {
      if (!step || typeof step !== 'object') return
      const label = step.name || step.uses || `step ${index + 1}`
      const scripts = []
      if (typeof step.run === 'string') scripts.push(step.run)
      if (step.with && typeof step.with.script === 'string') scripts.push(step.with.script)
      for (const script of scripts) {
        if (!BUILD.test(script)) continue
        found.push({ jobName, label, env: { ...workflowEnv, ...jobEnv, ...(step.env || {}) } })
      }
    })
  }
  return found
}

const dirArg = process.argv.indexOf('--dir')
const dir = dirArg === -1 ? '.github/workflows' : process.argv[dirArg + 1]

const problems = []
const rows = []

for (const file of readdirSync(dir).filter((f) => f.endsWith('.yml') || f.endsWith('.yaml')).sort()) {
  const text = readFileSync(join(dir, file), 'utf8')
  const found = invocationsIn(text)
  if (found.length === 0) continue

  const purpose = COMPILE_ONLY.has(file) ? 'compile-only' : ARTIFACT.has(file) ? 'artifact' : null
  if (!purpose) {
    problems.push(`${file}: ${found.length} build invocation(s) not classified (add the file to COMPILE_ONLY or ARTIFACT)`)
    rows.push([`${file} (${found.length})`, 'UNCLASSIFIED', 'fail'])
    continue
  }

  for (const inv of found) {
    const where = `${file} :: ${inv.jobName} :: ${inv.label}`
    if (purpose === 'compile-only') {
      if (!(OPT in inv.env)) problems.push(`${where}: build invocation lacks ${OPT} in its own env`)
      if (PUBLISH.test(text)) problems.push(`${file}: compile-only workflow publishes/packages/signs an artifact`)
    } else {
      if (!(CONFIG in inv.env)) problems.push(`${where}: build invocation lacks ${CONFIG} in its own env`)
      if (OPT in inv.env) problems.push(`${where}: artifact invocation must not carry ${OPT}`)
    }
  }
  const status = problems.some((p) => p.startsWith(file)) ? 'fail' : 'ok'
  rows.push([`${file} (${found.length})`, purpose, status])
}

const width = Math.max(...rows.map((r) => r[0].length), 10)
for (const [label, purpose, status] of rows) {
  console.log(`  ${status === 'ok' ? 'ok  ' : 'FAIL'} ${label.padEnd(width)}  ${purpose}`)
}

if (problems.length) {
  console.error(`\n${problems.length} problem(s):`)
  for (const p of problems) console.error(`  - ${p}`)
  process.exit(1)
}
const total = rows.reduce((sum, [label]) => sum + Number((label.match(/\((\d+)\)$/) || [, 0])[1] || 1), 0)
console.log(`\n${total} build invocation(s) classified and consistent.`)
