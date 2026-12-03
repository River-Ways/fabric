#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn } from 'node:child_process'
import { validateAdsGateEvidence } from './ads-gate-evidence.mjs'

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
// External proofs are accepted only when recorded against this exact checkout SHA.
// The validator rejects stale, future-dated, malformed, or cross-commit evidence.
async function readGitHead() {
  return await new Promise((resolve) => {
    const child = spawn('git', ['rev-parse', 'HEAD'], { stdio: ['ignore', 'pipe', 'ignore'], shell: false })
    let output = ''
    child.stdout.on('data', (chunk) => { output += chunk })
    child.on('close', (code) => resolve(code === 0 ? output.trim() : null))
    child.on('error', () => resolve(null))
  })
}
const evidencePath = process.env.ADS_GATE_EVIDENCE_FILE || 'artifacts/ads-gate/evidence.json'
const evidenceRaw = await read(evidencePath)
let evidenceManifest = null
try { if (evidenceRaw) evidenceManifest = JSON.parse(evidenceRaw) } catch { /* invalid manifest remains blocked */ }
const releaseSha = await readGitHead()
const evidence = validateAdsGateEvidence(evidenceManifest, releaseSha)
if (evidence.payment_lifecycle.valid) pass('Production payment lifecycle and revenue attribution evidence is current and matches this commit')
else block('Production payment lifecycle and revenue attribution evidence is missing or invalid: ' + evidence.payment_lifecycle.reason)
if (evidence.ci_execution.valid) pass('Successful GitHub Actions evidence is current and matches this commit')
else block('Successful GitHub Actions evidence is missing or invalid: ' + evidence.ci_execution.reason)
note('Evidence manifest is checked at ' + evidencePath + '; evidence must be independently reviewed before release approval')
note('Android/iOS signed artifacts and real-device acceptance are explicitly deferred from the 2026-10-05 web paid-acquisition closeout gate')
if (passwordSecurity?.includes('api.pwnedpasswords.com/range/') && passwordSecurity?.includes('Only the first 5 characters') && passwordSecurityTest?.includes('fails closed')) {
  pass('Compensating compromised-password control is implemented with HIBP k-anonymity and fail-closed tests')
  note('Supabase-native leaked-password protection is unavailable on the current plan; the application-layer control is the active compensating control')
} else {
  block('Avenize must have a verified compromised-password control before acquisition certification')
}
const freeCiProof = await read('.github/workflows/free-ci-proof.yml')
const freeSelfHostedCertification = await read('.github/workflows/free-self-hosted-certification.yml')
function workflowHasRunnerLabels(source, required) {
  if (!source) return false
  return source.split(/\r?\n/).some((line) => {
    const match = line.match(/^\s*runs-on:\s*\[([^\]]+)\]/i)
    if (!match) return false
    const labels = match[1].split(',').map((label) => label.trim().replace(/^['"]|['"]$/g, '').toLowerCase())
    return required.every((label) => labels.includes(label.toLowerCase()))
  })
}
function workflowHasHostedUbuntu(source) {
  return Boolean(source && /^\s*runs-on:\s*ubuntu-24\.04\s*$/im.test(source))
}
const runnerTargetsHostedFallback = workflowHasHostedUbuntu(runnerSmoke)
const runnerProofTargetsHostedFallback = workflowHasHostedUbuntu(freeCiProof)
const runnerTargetsFree = workflowHasRunnerLabels(runnerSmoke, ['self-hosted', 'avenize-free'])
const runnerTargetsFreeProof = workflowHasRunnerLabels(freeCiProof, ['self-hosted', 'avenize-free'])
if ((runnerTargetsHostedFallback && runnerProofTargetsHostedFallback) || (runnerTargetsFree && runnerTargetsFreeProof)) pass('Release-critical CI has an executable runner path (hosted fallback or avenize-free self-hosted)')
else fail('Release-critical CI runner wiring')
if (workflowHasRunnerLabels(freeSelfHostedCertification, ['self-hosted', 'avenize-free'])) pass('Full free self-hosted certification workflow targets avenize-free')
else fail('Full free self-hosted certification workflow wiring')
note('Runner labels are parsed as a set; additional labels such as Windows and X64 do not invalidate a valid avenize-free runner')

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
