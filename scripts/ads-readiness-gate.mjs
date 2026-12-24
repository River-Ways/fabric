#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn, execFileSync } from 'node:child_process'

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
// Check the real Supabase production database, never a disposable CI database.
// A repository checkbox or environment variable claiming "ready" is not proof.
async function verifyLiveDatabase() {
  const host = process.env.ADS_PRODUCTION_PGHOST || ''
  const user = process.env.ADS_PRODUCTION_PGUSER || ''
  const password = process.env.ADS_PRODUCTION_PGPASSWORD || ''
  const database = process.env.ADS_PRODUCTION_PGDATABASE || ''
  if (!host || !user || !password || !database) {
    block('Production DB readiness proof missing: read-only PG connection is required')
    return
  }
  if (!(host.endsWith('.supabase.co') || host.endsWith('.pooler.supabase.com'))) {
    fail('Production DB proof must target Supabase, never CI localhost')
    return
  }
  const runReadOnlyProbe = async (filePath) => new Promise((resolve) => {
    const child = spawn('psql', [
      '-X', '-At', '-F', ',', '-v', 'ON_ERROR_STOP=1',
      '-f', filePath,
    ], {
      timeout: 15000,
      env: {
        ...process.env,
        PGHOST: host,
        PGPORT: process.env.ADS_PRODUCTION_PGPORT || '5432',
        PGUSER: user,
        PGPASSWORD: password,
        PGDATABASE: database,
        PGOPTIONS: '-c default_transaction_read_only=on -c statement_timeout=10000',
      },
    })
    let stdout = ''
    child.stdout.on('data', (chunk) => { stdout += chunk.toString() })
    child.on('error', () => resolve({ code: 127, stdout: '' }))
    child.on('close', (code) => resolve({ code: code ?? 1, stdout }))
  })
  const query = await runReadOnlyProbe('tests/database/09_ads_live_readiness_readonly.sql')
  const usdTargeted = String(process.env.ADS_TARGET_CURRENCIES || 'NGN,USD')
    .split(',').map((value) => value.trim().toUpperCase()).includes('USD')
  if (usdTargeted) {
    const paddle = await runReadOnlyProbe('tests/database/43_ads_paddle_readiness_readonly.sql')
    const paddleRows = paddle.stdout.trim().split(/\r?\n/).filter(Boolean)
    const paddleValues = paddleRows.length === 1 ? paddleRows[0].split(',') : []
    if (paddle.code === 0 && paddleValues.length === 10 && paddleValues.every((value) => value === 't')) {
      pass('Live Paddle USD provider/settlement/index/role migrations verified')
    } else {
      block('Live Paddle USD schema, service role or idempotency protections are not deployed')
    }
  }
  const rows = query.stdout.trim().split(/\r?\n/).filter(Boolean)
  const fields = rows.length === 1 ? rows[0].split(',') : []
  if (query.code === 0 && fields.length === 11 && fields.every((value) => value === 't')) {
    pass('Live Supabase migrations, payment RPC privileges and frontend error ingest verified')
  } else {
    block('Production database still lacks required migrations, RPC permissions or error-ingest safeguards')
  }
}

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
await verifyLiveDatabase()

// Ad certification must cover every checkout currency that will be targeted.
// NGN uses Paystack; USD uses Paddle. A successful NGN checkout does NOT
// certify the globally advertised USD checkout. For a regional-only launch,
// explicitly scope ADS_TARGET_CURRENCIES=NGN and keep USD ads disabled.
const targetCurrencies = [...new Set(
  String(process.env.ADS_TARGET_CURRENCIES || 'NGN,USD')
    .split(',').map((value) => value.trim().toUpperCase()).filter(Boolean),
)]
if (!targetCurrencies.length || targetCurrencies.some((value) => !['NGN', 'USD'].includes(value))) {
  fail('Ads target currencies must be an explicit nonempty subset of NGN,USD')
} else {
  note('Certification is scoped only to ads targeting ' + targetCurrencies.join(', '))
  for (const currency of targetCurrencies) {
    const provider = currency === 'USD' ? 'Paddle' : 'Paystack'
    const reference = String(process.env['PRODUCTION_E2E_REFERENCE_' + currency] || '').trim()
    if (process.env.ADS_RUN_PAYMENT_PROOF !== '1' || !reference ||
        process.env.PRODUCTION_E2E_INIT_ONLY === '1') {
      block(provider + ' real production settlement + attribution proof is required for ' + currency + ' ads')
      continue
    }
    const result = await runCode('node', ['scripts/payment-production-proof.mjs'], {
      PRODUCTION_E2E_CURRENCY: currency,
      PRODUCTION_E2E_REFERENCE: reference,
      PRODUCTION_E2E_INIT_ONLY: '0',
    })
    if (result === 0) pass(provider + ' real production payment/entitlement/attribution evidence (' + currency + ')')
    else fail(provider + ' payment production proof failed for ' + currency)
  }
}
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
if (freeSelfHostedCertification?.includes('runs-on: [self-hosted, avenize-free]')) pass('Full free self-hosted certification workflow targets avenize-free')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
// Verify immutable CI evidence directly with GitHub; environment flags or a
// manually typed "passed" claim never substitute for a successful workflow run.
const ciRunId = String(process.env.ADS_SUCCESSFUL_CI_RUN_ID || '')
const ciToken = process.env.GITHUB_TOKEN || process.env.GH_TOKEN || ''
if (/^[1-9][0-9]*$/.test(ciRunId) && ciToken) {
  try {
    const head = execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim()
    const repo = process.env.GITHUB_REPOSITORY || 'akinsify00511-cpu/fabric'
    if (repo !== 'akinsify00511-cpu/fabric') throw new Error('Unexpected repository')
    const response = await fetch('https://api.github.com/repos/' + repo + '/actions/runs/' + ciRunId, {
      headers: {
        Authorization: 'Bearer ' + ciToken,
        Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      signal: AbortSignal.timeout(10000),
    })
    if (!response.ok) throw new Error('GitHub CI evidence could not be fetched')
    const run = await response.json()
    if (run.status === 'completed' && run.conclusion === 'success' &&
        run.name === 'CI' && run.head_sha === head) {
      pass('A successful full CI run is verified for this exact Git commit')
    } else {
      fail('CI run was not a successful full CI execution on the current commit')
    }
  } catch (error) {
    block('CI verification unavailable: ' + (error?.message || String(error)))
  }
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
  decision: hardFails.length ? 'NO-GO: SOURCE GATE FAILURE' : blockers.length ? 'NO-GO: EXTERNAL EVIDENCE REQUIRED' : 'AUTOMATED GATES PASSED: MANUAL PRODUCTION CERTIFICATION STILL REQUIRED',
  checks,
  summary: {
    passed: checks.filter((c) => c.status === 'PASS').length,
    failed: hardFails.length,
    blocked: blockers.length,
    notes: checks.filter((c) => c.status === 'NOTE').length,
  },
}, null, 2))

process.exitCode = hardFails.length ? 1 : blockers.length ? 2 : 0
