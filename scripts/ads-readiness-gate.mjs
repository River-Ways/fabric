#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn } from 'node:child_process'
import { hasRunnerLabel } from './lib/runner-targets.mjs'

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

async function run(command, args, label) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false })
    let stdout = ''
    let stderr = ''
    child.stdout.on('data', (chunk) => { stdout += chunk })
    child.stderr.on('data', (chunk) => { stderr += chunk })
    child.on('close', (code) => {
      if (code === 0) pass(label)
      else fail(label + (stderr.trim() ? ': ' + stderr.trim().split('\n').at(-1) : ''))
      resolve(code ?? 1)
    })
    child.on('error', (error) => {
      fail(label + ': ' + error.message)
      resolve(1)
    })
  })
}

// Returns the exit code WITHOUT recording a check. Used where the caller needs
// to interpret the code itself (e.g. the live verifier's exit 2 = external
// Cloudflare blocker, distinct from a repository defect).
async function runCode(command, args, env) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkg = await read('package.json')
const vercelConfig = await read('vercel.json')
const productionDeployGuard = await read('scripts/guarded-vercel-production-deploy.mjs')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

const vercelArtifactGate = await read('scripts/verify-vercel-build.mjs')
let packageScripts = {}
try { packageScripts = JSON.parse(pkg ?? '{}').scripts ?? {} } catch { /* malformed package.json is reported below */ }
let vercelSettings = {}
try { vercelSettings = JSON.parse(vercelConfig ?? '{}') } catch { /* malformed vercel.json is reported below */ }

if (packageScripts['verify:vercel-build'] === 'node scripts/verify-vercel-build.mjs' && vercelArtifactGate) {
  pass('Vercel Preview artifact-integrity gate is installed')
} else {
  fail('Vercel Preview artifact-integrity gate is missing')
}

if (
  packageScripts.deploy === 'npm run deploy:vercel:preview' &&
  packageScripts['deploy:vercel:preview'] &&
  packageScripts['deploy:vercel:production'] &&
  packageScripts['deploy:cloudflare']
) {
  pass('Vercel Preview is the default deploy target; Cloudflare is explicit legacy fallback')
} else {
  fail('Default deploy target must be Vercel Preview, with guarded production and explicit Cloudflare fallback')
}

if (
  vercelSettings?.git?.deploymentEnabled?.main === false &&
  String(vercelSettings?.buildCommand ?? '').includes('REQUIRE_DEPLOY_ENV=1') &&
  String(vercelSettings?.buildCommand ?? '').includes('verify:vercel-build') &&
  productionDeployGuard?.includes("AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1'") &&
  productionDeployGuard?.includes("AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS'") &&
  productionDeployGuard?.includes("AVENIZE_RELEASE_CERTIFICATION !== 'PASS'") &&
  productionDeployGuard?.includes("AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS'") &&
  productionDeployGuard?.includes("branch.stdout.trim() !== 'main'") &&
  productionDeployGuard?.includes("status.stdout.trim() !== ''") &&
  productionDeployGuard?.includes("head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()") &&
  productionDeployGuard?.includes("AVENIZE_APPROVED_RELEASE_SHA") &&
  productionDeployGuard?.includes("'--prod'")
) {
  pass('Vercel production auto-deploy is disabled and manual promotion is guarded by approval, evidence and main branch')
} else {
  fail('Vercel production deployment guard or build preflight is incomplete')
}

if (process.env.AVENIZE_VERCEL_PREVIEW_EVIDENCE === 'PASS') {
  pass('Exact-head Vercel Preview deployment and rendered acceptance evidence observed')
} else {
  block('Exact-head Vercel Preview deployment and rendered acceptance evidence not observed')
}

const approvedReleaseSha = process.env.AVENIZE_APPROVED_RELEASE_SHA?.toLowerCase()
const currentWorkflowSha = process.env.GITHUB_SHA?.toLowerCase()
if (approvedReleaseSha && currentWorkflowSha && approvedReleaseSha === currentWorkflowSha) {
  pass('Approved release SHA matches the exact workflow commit')
} else {
  block('Approved release SHA is missing or does not match the exact workflow commit')
}

if (process.env.AVENIZE_SECURITY_HEADERS_EVIDENCE === 'PASS') {
  pass('Vercel/edge security-header ownership and live Preview parity independently verified')
} else {
  block('Vercel/edge security-header ownership and live Preview parity not verified')
}

if (process.env.AVENIZE_RELEASE_CERTIFICATION === 'PASS') {
  pass('Pre-deployment Vercel release certification evidence observed')
} else {
  block('Pre-deployment Vercel release certification evidence not observed')
}

if (process.env.AVENIZE_PRODUCTION_EVIDENCE === 'PASS') {
  pass('Vercel Production promotion and origin/canonical-host cutover evidence observed')
} else {
  block('Vercel Production promotion and origin/canonical-host cutover remain unverified')
}

// Cloudflare remains only as the currently-serving legacy origin and rollback
// path until the Vercel Production cutover is independently verified.
if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) {
  pass('Legacy Cloudflare origin verifier remains fail-closed for rollback/parity checks')
} else {
  fail('Legacy Cloudflare origin verifier fail-closed behavior')
}

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')

if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')

if (process.env.CI) {
  note('CI environment detected; run the repository test/build gates through the CI runner')
} else {
  note('CI runner evidence is external; this gate does not substitute for CI')
}

// Until Vercel Production evidence exists, Cloudflare is still the live
// origin and must be checked honestly. After an independently verified Vercel
// cutover, retain Cloudflare as a rollback path without making it the primary
// acquisition target.
if (process.env.AVENIZE_PRODUCTION_EVIDENCE === 'PASS') {
  note('Vercel Production is the verified primary origin; Cloudflare is retained as a legacy rollback path')
} else if (process.env.ADS_SKIP_LIVE === '1') {
  block('Legacy Cloudflare current-origin verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
  if (liveCode === 0) {
    pass('Legacy Cloudflare current-origin HTTP verification passes before cutover')
  } else if (liveCode === 2) {
    block('Legacy Cloudflare current-origin HTTP verification is externally blocked by Cloudflare account settings')
  } else {
    fail('Legacy Cloudflare current-origin HTTP verification failed before cutover')
  }
}
block('A real production payment transaction lifecycle and revenue attribution must be verified end-to-end')
note('Android/iOS signed artifacts and real-device acceptance are explicitly deferred from the 2026-10-05 web paid-acquisition closeout gate')
if (passwordSecurity?.includes('api.pwnedpasswords.com/range/') && passwordSecurity?.includes('Only the first 5 characters') && passwordSecurityTest?.includes('fails closed')) {
  pass('Compensating compromised-password control is implemented with HIBP k-anonymity and fail-closed tests')
  note('Supabase-native leaked-password protection is unavailable on the current plan; the application-layer control is the active compensating control')
} else {
  block('Avenize must have a verified compromised-password control before acquisition certification')
}
const freeCiProof = await read('.github/workflows/free-ci-proof.yml')
const freeSelfHostedCertification = await read('.github/workflows/free-self-hosted-certification.yml')
const runnerTargetsHostedFallback = hasRunnerLabel(runnerSmoke, 'ubuntu-24.04')
const runnerProofTargetsHostedFallback = hasRunnerLabel(freeCiProof, 'ubuntu-24.04')
const runnerTargetsFree = hasRunnerLabel(runnerSmoke, 'avenize-free')
const runnerTargetsFreeProof = hasRunnerLabel(freeCiProof, 'avenize-free')
if ((runnerTargetsHostedFallback && runnerProofTargetsHostedFallback) || (runnerTargetsFree && runnerTargetsFreeProof)) pass('Release-critical CI has an executable runner path (hosted fallback or avenize-free self-hosted)')
else fail('Release-critical CI runner wiring')
const freeSelfHostedRunnerConfigured = /runs-on:\s*\[(?=[^\]]*\bself-hosted\b)(?=[^\]]*\bavenize-free\b)[^\]]*\]/m.test(freeSelfHostedCertification ?? '')
if (freeSelfHostedRunnerConfigured) pass('Full free self-hosted certification workflow targets avenize-free')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
if (process.env.ADS_CI_EVIDENCE === 'PASS') {
  pass('Exact-head GitHub Actions CI workflow completed successfully')
} else if (process.env.ADS_CI_EVIDENCE === 'FAIL') {
  fail('Exact-head GitHub Actions CI workflow failed')
} else {
  block('Exact-head GitHub Actions CI workflow success was not observed')
}

for (const [path, label] of [
  ['.github/workflows/free-security-certification.yml', 'Free security certification workflow'],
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
