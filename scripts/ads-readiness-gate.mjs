#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn } from 'node:child_process'

const checks = []

function pass(label) { checks.push({ status: 'PASS', label }) }
function fail(label) { checks.push({ status: 'FAIL', label }) }
function block(label) { checks.push({ status: 'BLOCKED', label }) }
function note(label) { checks.push({ status: 'NOTE', label }) }

async function exists(path) {
  try { await access(path); return true } catch { return false }
}

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}

// Returns the exit code WITHOUT recording a check. Used where the caller needs
// to interpret the live verifier's exit 2 = external Cloudflare blocker.
async function runCode(command, args, env) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkg = await read('package.json')
const wrangler = await read('wrangler.jsonc')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')

if (pkg?.includes('"deploy": "npm run deploy:cloudflare"')) pass('Authoritative deploy path is Cloudflare')
else fail('Authoritative deploy path is Cloudflare')

if (wrangler?.includes('"pattern": "app.avenize.com"') && wrangler?.includes('"custom_domain": true')) pass('app.avenize.com is declared as a Cloudflare custom domain')
else fail('app.avenize.com Cloudflare route declaration')

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) pass('Cloudflare live gate is fail-closed and recognizes external challenge blockers')
else fail('Cloudflare live gate fail-closed behavior')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')

if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')

if (process.env.CI) {
  note('CI environment detected; repository verification is executed by the configured CI provider')
} else {
  note('CI execution evidence is external; this gate does not substitute for the CI provider result')
}

// CircleCI is the release CI authority. GitHub is the source repository and
// historical GitHub Actions workflows are not accepted as current CI evidence.
// Inside CircleCI, CIRCLE_SHA1 identifies the exact source revision being built.
// The completed workflow result must still be independently observed as green.
const ciProvider = process.env.CIRCLECI === 'true' ? 'CircleCI' : ''
const ciRunSha = process.env.CIRCLE_SHA1 ?? ''
const ciTargetSha = process.env.AVENIZE_TARGET_SHA ?? process.env.CIRCLE_SHA1 ?? ''
const ciSourceSha = process.env.AVENIZE_SOURCE_SHA ?? process.env.CIRCLE_SHA1 ?? ''
const ciRunId = process.env.CIRCLE_WORKFLOW_ID ?? process.env.CIRCLE_BUILD_NUM ?? ''
const observedCircleStatus =
  process.env.AVENIZE_CIRCLECI_STATUS_STATE === 'success' &&
  process.env.AVENIZE_CIRCLECI_STATUS_CONTEXT === 'ci/circleci: verify,ci/circleci: python-contracts' &&
  process.env.AVENIZE_CIRCLECI_STATUS_SHA === ciTargetSha &&
  process.env.AVENIZE_CIRCLECI_STATUS_URL?.startsWith('https://app.circleci.com/') &&
  ciTargetSha === ciSourceSha
if (ciProvider && ciRunId && ciRunSha && ciRunSha === ciTargetSha && ciTargetSha === ciSourceSha) {
  pass(`CircleCI is executing the exact assessed commit ${ciRunSha.slice(0, 12)} (workflow ${ciRunId})`)
  note('The release certification job must depend on this successful verification job')
} else if (observedCircleStatus) {
  pass(`Completed CircleCI verification succeeded for exact commit ${ciTargetSha.slice(0, 12)}`)
} else {
  block('A completed successful CircleCI verification for the exact assessed commit must be observed before CI evidence can certify release')
}

if (process.env.ADS_SKIP_LIVE === '1') {
  block('Live Cloudflare HTTP/authentication verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
  if (liveCode === 0) pass('Live Cloudflare HTTP verification passes against production')
  else if (liveCode === 2) block('Live Cloudflare HTTP verification is externally blocked by Cloudflare account settings')
  else fail('Live Cloudflare HTTP verification failed against production')
}

block('A real production payment transaction lifecycle and revenue attribution must be verified end-to-end')

if (passwordSecurity?.includes('api.pwnedpasswords.com/range/') && passwordSecurity?.includes('Only the first 5 characters') && passwordSecurityTest?.includes('fails closed')) {
  pass('Compensating compromised-password control is implemented with HIBP k-anonymity and fail-closed tests')
  note('Supabase-native leaked-password protection is unavailable on the current plan; the application-layer control is the active compensating control')
} else {
  block('Avenize must have a verified compromised-password control before acquisition certification')
}

for (const [path, label] of [
  ['.github/workflows/free-security-certification.yml', 'Historical GitHub security certification workflow (not the CI authority)'],
  ['.github/workflows/production-browser-certification.yml', 'Production Playwright certification workflow'],
  ['.github/workflows/performance-certification.yml', 'k6 performance certification workflow'],
  ['tests/performance/production-smoke.js', 'k6 production smoke test'],
]) {
  if (await exists(path)) pass(label + ' is installed')
  else fail(label + ' is missing')
}

const hardFails = checks.filter((c) => c.status === 'FAIL')
const blockers = checks.filter((c) => c.status === 'BLOCKED')
console.log(JSON.stringify({
  gate: 'AVENIZE_ADS_READINESS',
  decision: hardFails.length ? 'NO-GO: SOURCE GATE FAILURE' : 'NO-GO: EXTERNAL EVIDENCE REQUIRED',
  checks,
  summary: {
    passed: checks.filter((c) => c.status === 'PASS').length,
    failed: hardFails.length,
    blocked: blockers.length,
    notes: checks.filter((c) => c.status === 'NOTE').length,
  },
}, null, 2))

process.exitCode = hardFails.length ? 1 : 2
