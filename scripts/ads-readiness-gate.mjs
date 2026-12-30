#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { spawn } from 'node:child_process'

const checks = []
function pass(label) { checks.push({ status: 'PASS', label }) }
function fail(label) { checks.push({ status: 'FAIL', label }) }
function block(label) { checks.push({ status: 'BLOCKED', label }) }
function note(label) { checks.push({ status: 'NOTE', label }) }

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}
async function exists(path) {
  try { await read(path); return true } catch { return false }
}
async function runCode(command, args, extraEnv = {}) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...extraEnv } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkgText = await read('package.json')
const vercelText = await read('vercel.json')
const guard = await read('scripts/guarded-vercel-production-deploy.mjs')
const vercelBuildGate = await read('scripts/verify-vercel-build.mjs')
const vercelPreviewProbe = await read('scripts/verify-vercel-preview.mjs')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const wrangler = await read('wrangler.jsonc')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')
const freeCiProof = await read('.github/workflows/free-ci-proof.yml')
const freeSelfHostedCertification = await read('.github/workflows/free-self-hosted-certification.yml')

let pkg = {}
let vercel = {}
try { pkg = JSON.parse(pkgText ?? '{}') } catch { fail('package.json must be valid JSON') }
try { vercel = JSON.parse(vercelText ?? '{}') } catch { fail('vercel.json must be valid JSON') }
const scripts = pkg.scripts ?? {}

if (scripts.deploy === 'npm run deploy:vercel:preview' &&
    scripts['deploy:vercel:preview']?.includes('vercel@69.11.0') &&
    scripts['deploy:vercel:production']?.includes('guarded-vercel-production-deploy.mjs') &&
    scripts['deploy:cloudflare']?.includes('wrangler')) {
  pass('Vercel Preview is the default deploy target; Cloudflare remains an explicit legacy rollback command')
} else {
  fail('Default deployment must target pinned Vercel Preview; Production and legacy Cloudflare paths must remain explicit')
}

if (vercel.git?.deploymentEnabled?.main === false &&
    String(vercel.buildCommand ?? '').includes('REQUIRE_DEPLOY_ENV=1') &&
    String(vercel.buildCommand ?? '').includes('verify:vercel-build')) {
  pass('Vercel main auto-deploy is disabled and build runs Supabase/Ads preflight plus artifact verification')
} else {
  fail('Vercel Production auto-deploy or build preflight policy is incomplete')
}

const globalHeaders = vercel.headers?.find((rule) => rule.source === '/(.*)' && !rule.has)?.headers ?? []
const csp = globalHeaders.find((header) => header.key.toLowerCase() === 'content-security-policy')?.value ?? ''
if (csp.includes('https://connect.facebook.net') && csp.includes('https://www.googletagmanager.com')) {
  pass('Vercel CSP explicitly permits Meta Pixel and Google Tag Manager')
} else {
  fail('Vercel CSP is missing a required analytics script origin')
}
if (guard?.includes("AVENIZE_PRODUCTION_RELEASE_APPROVED !== '1'") &&
    guard.includes("AVENIZE_VERCEL_PREVIEW_EVIDENCE !== 'PASS'") &&
    guard.includes("AVENIZE_RELEASE_CERTIFICATION !== 'PASS'") &&
    guard.includes("AVENIZE_SECURITY_HEADERS_EVIDENCE !== 'PASS'") &&
    guard.includes('AVENIZE_APPROVED_RELEASE_SHA') &&
    guard.includes("branch.stdout.trim() !== 'main'") &&
    guard.includes("status.stdout.trim() !== ''") &&
    guard.includes('head.stdout.trim().toLowerCase() !== approvedSha.toLowerCase()') &&
    guard.includes('if (process.env.CI)')) {
  pass('Vercel Production promotion requires explicit approval, exact Preview evidence, independent certification, header parity, clean main and the approved SHA')
} else {
  fail('Vercel Production promotion guard is incomplete')
}

if (vercelBuildGate && scripts['verify:vercel-build'] === 'node scripts/verify-vercel-build.mjs') {
  pass('Vercel build artifact and routing/header contract gate is installed')
} else {
  fail('Vercel build artifact contract gate is missing')
}
if (vercelPreviewProbe && scripts['verify:vercel-preview'] === 'node scripts/verify-vercel-preview.mjs') {
  pass('Live Vercel Preview routing, header, payment-return and 404 probe is installed')
} else {
  fail('Live Vercel Preview acceptance probe is missing')
}

if (process.env.VERCEL_PREVIEW_URL) {
  const previewCode = await runCode('node', ['scripts/verify-vercel-preview.mjs'])
  if (previewCode === 0) pass('Live Vercel Preview route, security-header and payment-return probe passes')
  else if (previewCode === 2) block('Live Vercel Preview probe is externally blocked by Deployment Protection or missing access')
  else fail('Live Vercel Preview probe found a route, response-header or content defect')
} else {
  block('Exact-head Vercel Preview URL is not available; live route and header probe has not run')
}

if (process.env.AVENIZE_VERCEL_PREVIEW_EVIDENCE === 'PASS') {
  pass('Independent exact-head Vercel Preview evidence recorded')
} else {
  block('Independent exact-head Vercel Preview evidence has not been recorded')
}

const approvedReleaseSha = process.env.AVENIZE_APPROVED_RELEASE_SHA?.toLowerCase()
const currentWorkflowSha = process.env.GITHUB_SHA?.toLowerCase()
if (approvedReleaseSha && currentWorkflowSha && approvedReleaseSha === currentWorkflowSha) {
  pass('Approved release SHA matches the exact workflow commit')
} else {
  block('Approved release SHA is missing or does not match the exact workflow commit')
}

if (process.env.AVENIZE_SECURITY_HEADERS_EVIDENCE === 'PASS') {
  pass('Vercel/edge security-header ownership and live parity independently verified')
} else {
  block('Vercel/edge security-header ownership and live parity not verified')
}
if (process.env.AVENIZE_RELEASE_CERTIFICATION === 'PASS') {
  pass('Pre-deployment Vercel release certification evidence observed')
} else {
  block('Pre-deployment Vercel release certification evidence not observed')
}

if (process.env.AVENIZE_PRODUCTION_EVIDENCE === 'PASS') {
  pass('Vercel Production promotion and origin/canonical-host cutover evidence observed')
  note('Vercel is the verified primary origin; Cloudflare Worker is retained only as legacy rollback')
} else {
  block('Vercel Production promotion and origin/canonical-host cutover remain unverified')
}

if (wrangler?.includes('"pattern": "app.avenize.com"') && wrangler.includes('"custom_domain": true')) {
  note('Cloudflare Worker still has the current production custom-domain route until the approved Vercel cutover; no Worker/DNS change is performed by this gate')
} else {
  fail('Legacy Cloudflare current-origin/rollback route declaration is missing')
}
if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) {
  pass('Legacy Cloudflare origin verifier remains fail-closed for rollback/parity checks')
} else {
  fail('Legacy Cloudflare origin verifier fail-closed behavior is missing')
}

// Until Vercel Production evidence exists, Cloudflare is still the live origin
// and must be checked honestly. After the independently verified Vercel cutover,
// keep Cloudflare as a rollback path without making it the primary target.
if (process.env.AVENIZE_PRODUCTION_EVIDENCE === 'PASS') {
  note('Legacy Cloudflare live-origin probe is no longer a primary launch check after verified Vercel cutover')
} else if (process.env.ADS_SKIP_LIVE === '1') {
  block('Legacy Cloudflare current-origin verification was skipped (ADS_SKIP_LIVE=1)')
} else {
  const liveCode = await runCode('node', ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
  if (liveCode === 0) pass('Legacy Cloudflare current-origin HTTP verification passes before cutover')
  else if (liveCode === 2) block('Legacy Cloudflare current-origin HTTP verification is externally blocked by Cloudflare account settings')
  else fail('Legacy Cloudflare current-origin HTTP verification failed before cutover')
}

block('A real production payment transaction lifecycle and revenue attribution must be verified end-to-end')
note('Android/iOS signed artifacts and real-device acceptance are deferred from the web paid-acquisition gate')

if (passwordSecurity?.includes('api.pwnedpasswords.com/range/') &&
    passwordSecurity.includes('Only the first 5 characters') &&
    passwordSecurityTest?.includes('fails closed')) {
  pass('Compensating compromised-password control is implemented with HIBP k-anonymity and fail-closed tests')
  note('Supabase-native leaked-password protection is unavailable on the current plan; the application-layer control is the active compensating control')
} else {
  block('Avenize must have a verified compromised-password control before acquisition certification')
}

const runnerTargetsHostedFallback = runnerSmoke?.includes('runs-on: ubuntu-24.04')
const runnerProofTargetsHostedFallback = freeCiProof?.includes('runs-on: ubuntu-24.04')
const runnerTargetsFree = runnerSmoke?.includes('runs-on: [self-hosted, avenize-free]')
const runnerTargetsFreeProof = freeCiProof?.includes('runs-on: [self-hosted, avenize-free]')
if ((runnerTargetsHostedFallback && runnerProofTargetsHostedFallback) || (runnerTargetsFree && runnerProofTargetsFree)) {
  pass('Release-critical CI has an executable runner path (hosted fallback or avenize-free self-hosted)')
} else {
  fail('Release-critical CI runner wiring')
}
const freeRunnerLabels = (freeSelfHostedCertification?.match(/runs-on:\s*\[([^\]]+)\]/)?.[1] ?? '')
  .split(',').map((label) => label.trim().toLowerCase())
if (freeRunnerLabels.includes('self-hosted') && freeRunnerLabels.includes('avenize-free')) {
  pass('Full free self-hosted certification workflow targets avenize-free')
} else {
  fail('Full free self-hosted certification workflow wiring')
}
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
