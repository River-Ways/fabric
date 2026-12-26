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
// external edge/DNS blocker, distinct from a repository defect).
async function runCode(command, args, env) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkg = await read('package.json')
const vercelConfig = await read('vercel.json')
const vercelGate = await read('scripts/verify-vercel-production.mjs')
const vercelContract = await read('scripts/verify-vercel-config.mjs')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

if (pkg?.includes('"deploy": "vercel deploy --prod"')) pass('Authoritative deploy path is Vercel')
else fail('Authoritative deploy path is Vercel')

if (vercelConfig?.includes('"main": true') && vercelContract?.includes('main is enabled for production Git deployment')) pass('Vercel main-branch production deployment contract is installed')
else fail('Vercel main-branch production deployment contract')

if (vercelGate?.includes('VERIFY_VERCEL_LIVE') && vercelContract?.includes("new URL(targetPath, 'https://fps.goog')") && vercelContract.includes('first-party metrics gateway routes to the Vercel function')) pass('Vercel live gate verifies the production host and first-party measurement gateway')
else fail('Vercel live gate and measurement gateway verification')

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && pkg?.includes('"deploy:cloudflare"')) note('Cloudflare remains an explicit, separately verified fallback; it is not the authoritative deploy target')
else fail('Cloudflare fallback deployment verification')

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) note('Cloudflare fallback verifier remains fail-closed and recognizes external challenge blockers')
else fail('Cloudflare fallback verifier fail-closed behavior')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')

if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')

if (process.env.CI) {
  note('CI environment detected; run the repository test/build gates through the CI runner')
} else {
  note('CI runner evidence is external; this gate does not substitute for CI')
}

// Live Vercel-primary reachability is VERIFIABLE rather than assumed. The
// production domains may still be shielded by the existing Cloudflare edge while
// DNS remains unchanged. Exit 0 = live and correct (PASS), exit 2 = an external
// edge/DNS blocker (BLOCKED), any other failure = a source/configuration defect
// (FAIL). Skip only explicitly, and report the resulting blocker.
if (process.env.ADS_SKIP_LIVE === '1') {
  block('Live Vercel HTTP/authentication verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-vercel-production.mjs'], { VERIFY_VERCEL_LIVE: '1' })
  if (liveCode === 0) {
    pass('Live Vercel HTTP, security headers, routes and measurement gateway pass against production')
  } else if (liveCode === 2) {
    block('Live Vercel production verification is externally blocked by the current edge/DNS path')
  } else {
    fail('Live Vercel production verification failed against the configured production hosts')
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
const runnerTargetsHostedFallback = runnerSmoke?.includes('runs-on: ubuntu-24.04')
const runnerProofTargetsHostedFallback = freeCiProof?.includes('runs-on: ubuntu-24.04')
const runnerTargetsFree = runnerSmoke?.includes('runs-on: [self-hosted, avenize-free]')
const runnerTargetsFreeProof = freeCiProof?.includes('runs-on: [self-hosted, avenize-free]')
if ((runnerTargetsHostedFallback && runnerProofTargetsHostedFallback) || (runnerTargetsFree && runnerTargetsFreeProof)) pass('Release-critical CI has an executable runner path (hosted fallback or avenize-free self-hosted)')
else fail('Release-critical CI runner wiring')
const freeSelfHostedRunnerLine = freeSelfHostedCertification?.split(/\r?\n/).find(line => line.trimStart().startsWith('runs-on:')) ?? ''
const freeSelfHostedRunnerLabels = (freeSelfHostedRunnerLine.match(/\[([^\]]+)\]/)?.[1] ?? '')
  .split(',').map(label => label.trim().replace(/^['"]|['"]$/g, '').toLowerCase()).filter(Boolean)
const freeSelfHostedTargetsAvenize = freeSelfHostedRunnerLabels.includes('self-hosted') && freeSelfHostedRunnerLabels.includes('avenize-free') && freeSelfHostedRunnerLabels.includes('windows') && freeSelfHostedRunnerLabels.includes('x64')
if (freeSelfHostedTargetsAvenize) pass('Full free self-hosted certification workflow targets the owner-controlled Windows x64 avenize-free runner')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
block('A successful GitHub Actions execution must be observed before CI evidence can certify release')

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
