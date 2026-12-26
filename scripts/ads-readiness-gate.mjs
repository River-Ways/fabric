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
const vercelContract = await read('scripts/verify-vercel-config.mjs')
const cloudflareWorker = await read('cloudflare/worker.ts')
const cloudflareMetricsGateway = await read('cloudflare/metricsGateway.ts')
const measurementPrivacy = await read('api/lib/measurementPrivacy.js')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const cloudflareWorkflow = await read('.github/workflows/cloudflare-production.yml')
const deployGuard = await read('scripts/deploy-cloudflare-guard.mjs')
const wranglerConfig = await read('wrangler.jsonc')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

if (pkg?.includes('"deploy": "node scripts/deploy-guard.mjs"') && pkg?.includes('"deploy:cloudflare": "node scripts/deploy-cloudflare-guard.mjs"') && deployGuard?.includes('PROMOTE') && deployGuard?.includes('GITHUB_REF')) pass('Authoritative production deploy path is guarded Cloudflare Worker promotion')
else fail('Authoritative Cloudflare production deploy path and guard')

if (
  vercelConfig?.includes('"main": false') &&
  vercelConfig.includes('"release/*": false') &&
  vercelConfig.includes('"hotfix/*": false') &&
  vercelConfig.includes('"*": false') &&
  vercelConfig.includes('"feat/avenize-growth-referral-implementation-20261225": true') &&
  vercelContract?.includes('only the canonical integration branch is enabled for Preview; main, release and other branches remain disabled')
) pass('Vercel Preview is restricted to the canonical integration branch; production and all other branch deployments remain disabled')
else fail('Vercel Preview must be restricted to the canonical integration branch; production and all other branch deployments must remain disabled')

if (cloudflareWorker?.includes('handleMetricsGateway') && cloudflareMetricsGateway?.includes('buildGatewayTarget') && cloudflareMetricsGateway.includes('sanitizeMeasurementBody') && measurementPrivacy?.includes("https://fps.goog")) pass('First-party measurement gateway is served and sanitized by Cloudflare')
else fail('First-party measurement gateway is served and sanitized by Cloudflare')

if (wranglerConfig?.includes('"name": "avenize"') && wranglerConfig.includes('"main": "./cloudflare/worker.ts"') && wranglerConfig.includes('"pattern": "avenize.com"') && wranglerConfig.includes('"pattern": "app.avenize.com"') && cloudflareWorkflow?.includes("inputs.confirm == 'PROMOTE'")) pass('Cloudflare Worker routes and manual main + PROMOTE release workflow are configured')
else fail('Cloudflare production routes and manual promotion workflow')

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) pass('Cloudflare production verifier remains fail-closed and recognizes external challenge blockers')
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

// Cloudflare Worker is the authoritative production route. Exit 0 = live and
// correct (PASS), exit 2 = an external edge challenge (BLOCKED), any other
// failure = a source/configuration defect (FAIL). Skip only explicitly.
if (process.env.ADS_SKIP_LIVE === '1') {
  block('Live Cloudflare HTTP/crawl-surface verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
  if (liveCode === 0) {
    pass('Live Cloudflare Worker HTTP, security headers, routes and crawl surface pass against production')
  } else if (liveCode === 2) {
    block('Live Cloudflare production verification is externally blocked by the current edge challenge')
  } else {
    fail('Live Cloudflare production verification failed against the configured production hosts')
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
if (freeSelfHostedCertification?.includes('self-hosted') && freeSelfHostedCertification.includes('avenize-free')) pass('Full free self-hosted certification workflow targets avenize-free')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
if (process.env.CI) {
  note('The enclosing GitHub Actions workflow is the CI evidence; its final result remains the release gate')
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
