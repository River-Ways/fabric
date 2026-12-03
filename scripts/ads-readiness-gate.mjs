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
    const child = spawn(command, args, { stdio: 'pipe', shell: process.platform === 'win32' })
    let stdout = ''
    let stderr = ''
    child.stdout.on('data', (chunk) => { stdout += chunk })
    child.stderr.on('data', (chunk) => { stderr += chunk })
    child.on('close', (code) => {
      if (code === 0) {
        pass(label)
      } else {
        // Preserve actionable checker output. Python constitution gates write
        // diagnostics to stdout, so reporting only the last stderr line hid
        // the exact UI/brand violation from the release evidence ledger.
        const detail = [stdout.trim(), stderr.trim()]
          .filter(Boolean)
          .join('\n')
          .split('\n')
          .slice(-12)
          .join(' | ')
        fail(label + (detail ? ': ' + detail : ''))
      }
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
const wrangler = await read('wrangler.jsonc')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

if (pkg?.includes('"deploy": "npm run deploy:cloudflare"')) pass('Authoritative deploy path is Cloudflare')
else fail('Authoritative deploy path is Cloudflare')

if (wrangler?.includes('"pattern": "app.avenize.com/*"') && wrangler?.includes('"zone_id": "9b436b45094467746d491a6d8e0d20e3"')) pass('app.avenize.com is declared as an existing Cloudflare Worker route')
else fail('app.avenize.com Cloudflare Worker route declaration')

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

// Keep brand identity and the core UI contract inside the same Ads Gate result.
if (pkg?.includes('"avenize:brand:check"') && pkg?.includes('"avenize:ui:constitution"')) {
  await run('npm', ['run', 'avenize:brand:check'], 'Avenize brand constitution')
  await run('npm', ['run', 'avenize:ui:constitution'], 'Avenize UI constitution')
} else {
  fail('Avenize brand/UI constitution scripts are missing from package.json')
}

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) pass('Cloudflare live gate is fail-closed and recognizes external challenge blockers')
else fail('Cloudflare live gate fail-closed behavior')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')

if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')

if (process.env.CI) {
  note('CI environment detected; run the repository test/build gates through the CI runner')
} else {
  note('CI runner evidence is external; this gate does not substitute for CI')
}

// Live Cloudflare reachability is now VERIFIABLE rather than assumed. It used to
// be an unconditional block from when a Managed Challenge shielded every probe.
// Running the real verifier gives an honest three-way result: exit 0 = live and
// correct (PASS), exit 2 = an external Cloudflare account blocker (BLOCKED), any
// other failure = a repository/configuration defect (FAIL). Skip the live probe
// only when the network is unavailable, and say so rather than guessing.
if (process.env.ADS_SKIP_LIVE === '1') {
  block('Live Cloudflare HTTP/authentication verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
  if (liveCode === 0) {
    pass('Live Cloudflare HTTP verification passes against production')
  } else if (liveCode === 2) {
    block('Live Cloudflare HTTP verification is externally blocked by Cloudflare account settings')
  } else {
    fail('Live Cloudflare HTTP verification failed against production')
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
const runnerTargetsHosted = runnerSmoke?.includes('runs-on: ubuntu-24.04')
const runnerProofTargetsHosted = freeCiProof?.includes('runs-on: ubuntu-24.04')
const securityCertification = await read('.github/workflows/free-security-certification.yml')
const browserCertification = await read('.github/workflows/production-browser-certification.yml')
const performanceCertification = await read('.github/workflows/performance-certification.yml')

// Avenize release verification must not depend on an owner-operated runner.
// GitHub-hosted runners are the supported execution path; the historical
// self-hosted workflow may remain manual-only, but is never a release prerequisite.
if (runnerTargetsHosted && runnerProofTargetsHosted) {
  pass('Release-critical CI has a GitHub-hosted runner path')
} else {
  fail('Release-critical CI must use GitHub-hosted runners')
}
for (const [workflow, label] of [
  [securityCertification, 'Security certification'],
  [browserCertification, 'Production browser certification'],
  [performanceCertification, 'Performance certification'],
]) {
  if (workflow && /runs-on:\s*ubuntu(?:-24\.04|-latest)/.test(workflow)) {
    pass(label + ' uses GitHub-hosted runners')
  } else {
    fail(label + ' must use GitHub-hosted runners')
  }
}
if (freeSelfHostedCertification?.includes('runs-on: [self-hosted')) {
  note('Legacy self-hosted certification remains optional and is not required for Ads Gate')
} else {
  note('No self-hosted certification workflow is required for Ads Gate')
}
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
