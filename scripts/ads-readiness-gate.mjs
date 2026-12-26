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
// Cloudflare blocker, distinct from a repository defect).
async function successfulCiRunEvidence() {
  const repository = process.env.GITHUB_REPOSITORY
  const sha = process.env.GITHUB_PR_HEAD_SHA || process.env.GITHUB_SHA
  const token = process.env.GITHUB_TOKEN
  if (!repository || !sha || !token) return null

  const apiBase = process.env.GITHUB_API_URL || 'https://api.github.com'
  const endpoint = new URL(`${apiBase}/repos/${repository}/actions/runs`)
  endpoint.searchParams.set('head_sha', sha)
  endpoint.searchParams.set('per_page', '100')
  const waitMs = Number(process.env.AVENIZE_CI_EVIDENCE_WAIT_MS || 12 * 60 * 1000)
  const pollMs = Number(process.env.AVENIZE_CI_EVIDENCE_POLL_MS || 15000)
  const deadline = Date.now() + waitMs

  while (Date.now() < deadline) {
    try {
      const response = await fetch(endpoint, {
        headers: {
          Authorization: `Bearer ${token}`,
          Accept: 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      })
      if (!response.ok) return null
      const payload = await response.json()
      const ciRuns = (payload.workflow_runs ?? []).filter((run) =>
        run.name === 'CI' && run.head_sha === sha
      )
      const successful = ciRuns.find((run) =>
        run.status === 'completed' && run.conclusion === 'success'
      )
      if (successful) return successful

      const stillRunning = ciRuns.some((run) =>
        run.status === 'queued' || run.status === 'in_progress' || run.status === 'pending'
      )
      if (ciRuns.length > 0 && !stillRunning) return null
    } catch {
      // Retry transient API/network failures until the bounded deadline.
    }
    await new Promise((resolve) => setTimeout(resolve, pollMs))
  }
  return null
}

async function runCode(command, args, env) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkg = await read('package.json')
const wrangler = await read('wrangler.jsonc')
const vercelConfig = await read('vercel.json')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

if (pkg?.includes('"deploy": "npm run deploy:cloudflare"')) pass('Existing live production delivery remains on Cloudflare until an approved Vercel cutover')
else fail('Existing production delivery configuration is not explicitly identified')

if (wrangler?.includes('"pattern": "app.avenize.com"') && wrangler?.includes('"custom_domain": true')) pass('Current app.avenize.com Cloudflare route is declared for safe transition')
else fail('Current app.avenize.com Cloudflare route declaration')

let vercelCandidateSafe = false
try {
  const parsed = JSON.parse(vercelConfig ?? 'null')
  vercelCandidateSafe = parsed?.git?.deploymentEnabled?.main === false && parsed?.github?.autoAlias === false
} catch {
  vercelCandidateSafe = false
}
if (vercelCandidateSafe) pass('Vercel candidate configuration is present and automatic main promotion/aliasing remains disabled pending approved cutover')
else fail('Vercel candidate configuration must preserve the no-auto-production-promotion safeguard')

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
const freeRunnerLine = freeSelfHostedCertification?.split('\n').find((line) => line.trimStart().startsWith('runs-on:')) ?? ''
const openBracket = freeRunnerLine.indexOf('[')
const closeBracket = freeRunnerLine.indexOf(']')
const freeRunnerLabels = openBracket >= 0 && closeBracket > openBracket
  ? freeRunnerLine.slice(openBracket + 1, closeBracket).split(',').map((label) => label.trim())
  : []
const fullFreeRunnerWired = freeSelfHostedCertification?.includes('workflow_dispatch:') &&
  ['self-hosted', 'Windows', 'X64', 'avenize-free'].every((label) => freeRunnerLabels.includes(label))
if (fullFreeRunnerWired) pass('Full free self-hosted certification workflow targets the documented Windows x64 avenize-free runner')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
const successfulCiRun = await successfulCiRunEvidence()
if (successfulCiRun) {
  pass(`Successful CI run ${successfulCiRun.id} observed for exact candidate SHA ${successfulCiRun.head_sha?.slice(0, 12)}`)
} else {
  block('A successful GitHub Actions execution must be observed before CI evidence can certify release')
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
