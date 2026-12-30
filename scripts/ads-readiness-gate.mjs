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

async function verifyExactHeadCiEvidence() {
  const repository = process.env.GITHUB_REPOSITORY || ''
  const commitSha = process.env.AVENIZE_COMMIT_SHA || process.env.GITHUB_SHA || ''
  const token = process.env.GITHUB_TOKEN || ''
  const apiBase = (process.env.GITHUB_API_URL || 'https://api.github.com').replace(/\\/$/, '')
  const required = ['CI', 'Avenize Chain Verification']
  if (!repository || !/^[a-f0-9]{40}$/i.test(commitSha) || !token) {
    return { status: 'BLOCKED', evidence: 'Exact-head CI verification requires the repository, full commit SHA and read-only GitHub Actions token.' }
  }

  const deadline = Date.now() + 15 * 60 * 1000
  let latest = []
  while (Date.now() < deadline) {
    const endpoint = new URL(apiBase + '/repos/' + repository + '/actions/runs')
    endpoint.searchParams.set('head_sha', commitSha)
    endpoint.searchParams.set('event', 'pull_request')
    endpoint.searchParams.set('per_page', '100')
    let response
    try {
      response = await fetch(endpoint, {
        headers: {
          Authorization: 'Bearer ' + token,
          Accept: 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      })
    } catch {
      return { status: 'BLOCKED', evidence: 'GitHub Actions status could not be reached; exact-head CI evidence remains unverified.' }
    }
    if (!response.ok) {
      return { status: 'BLOCKED', evidence: 'GitHub Actions status API returned HTTP ' + response.status + '; exact-head CI evidence remains unverified.' }
    }

    const payload = await response.json()
    const runs = Array.isArray(payload.workflow_runs) ? payload.workflow_runs : []
    latest = required.map((name) => {
      const run = runs.find((candidate) => candidate.name === name && candidate.head_sha === commitSha)
      return run ? { name, status: run.status, conclusion: run.conclusion, id: run.id } : { name, status: 'not_found', conclusion: null }
    })

    const completedFailures = latest.filter((run) => run.status === 'completed' && run.conclusion !== 'success')
    if (completedFailures.length) {
      return {
        status: 'FAIL',
        evidence: 'Exact-head required workflow failure: ' + completedFailures.map((run) => run.name + '=' + run.conclusion).join(', '),
      }
    }
    if (latest.length === required.length && latest.every((run) => run.status === 'completed' && run.conclusion === 'success')) {
      return {
        status: 'PASS',
        evidence: 'Exact-head GitHub Actions CI and fresh database Chain Verification both completed successfully for ' + commitSha + '.',
      }
    }
    await new Promise((resolve) => setTimeout(resolve, 15000))
  }

  return {
    status: 'BLOCKED',
    evidence: 'Timed out waiting for exact-head CI and Chain Verification: ' + latest.map((run) => run.name + '=' + run.status + (run.conclusion ? '/' + run.conclusion : '')).join(', '),
  }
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
    // Inherit output so the live verifier's exact PASS/FAIL/Cloudflare
    // challenge evidence is preserved in the Actions log.
    const child = spawn(command, args, { stdio: 'inherit', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', (error) => {
      process.stderr.write('Live verifier could not start: ' + error.message)
      resolve(127)
    })
  })
}

const pkg = await read('package.json')
const wrangler = await read('wrangler.jsonc')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const vercelConfig = await read('vercel.json')
const vercelPreviewWorkflow = await read('.github/workflows/cloudflare-preview.yml')
const deploymentDocs = await read('DEPLOY.md')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const productionEvidenceWorkflow = await read('.github/workflows/production-evidence.yml')
const paymentProof = await read('scripts/payment-production-proof.mjs')
const authFunnel = await read('scripts/run-production-auth-funnel.mjs')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

const currentCloudflareRoutes = wrangler?.includes('"pattern": "avenize.com"')
  && wrangler?.includes('"pattern": "app.avenize.com"')
  && wrangler?.includes('"custom_domain": true')
const deployStillCloudflare = pkg?.includes('"deploy": "npm run deploy:cloudflare"')

if (currentCloudflareRoutes && deployStillCloudflare) {
  pass('Current custom-domain serving path is explicitly Cloudflare; no Vercel cutover is implied')
} else {
  fail('Current production serving path and default deploy command are not aligned')
}

if (currentCloudflareRoutes) pass('Cloudflare custom-domain routes for marketing and app hosts are declared')
else fail('Cloudflare custom-domain route declaration')

if (
  vercelConfig?.includes('"deploymentEnabled": false')
  && vercelPreviewWorkflow?.includes('scripts/vercel/deploy-preview.mjs')
  && vercelPreviewWorkflow?.includes('AVENIZE_COMMIT_SHA')
) {
  pass('Vercel is isolated to exact-SHA PR Preview deployments')
} else {
  fail('Vercel PR Preview must be exact-SHA and isolated from Production')
}

if (
  deploymentDocs?.includes('Vercel is the selected target')
  && deploymentDocs?.includes('The cutover is not complete')
) {
  block('Vercel Production cutover is pending; Cloudflare still owns custom-domain routes, so a READY Vercel deployment is not live-route proof')
} else {
  fail('Hosting source-of-truth and cutover state must be documented explicitly')
}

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
  const liveCode = await runCode(process.execPath, ['scripts/verify-cloudflare-production.mjs'], { VERIFY_CLOUDFLARE_LIVE: '1' })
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
const freeRunnerLabels = freeSelfHostedCertification?.match(/^\s+runs-on:\s*\[([^\]]+)\]/m)?.[1]
  ?.split(',').map(label => label.trim().toLowerCase()) ?? []
const freeRunnerTriggers = freeSelfHostedCertification?.match(/^on:\s*([\s\S]*?)(?=^[^\s#]|$)/m)?.[1] ?? ''
const freeRunnerIsManualOnly = /workflow_dispatch:/m.test(freeRunnerTriggers) && !/^\s*(pull_request|push):/m.test(freeRunnerTriggers)
const freeRunnerIsDedicatedWindows = ['self-hosted', 'windows', 'x64', 'avenize-free'].every(label => freeRunnerLabels.includes(label))
if (freeRunnerIsDedicatedWindows && freeRunnerIsManualOnly) pass('Full free self-hosted certification workflow targets the dedicated Windows x64 avenize-free runner (manual only)')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
const ciEvidence = await verifyExactHeadCiEvidence()
if (ciEvidence.status === 'PASS') pass(ciEvidence.evidence)
else if (ciEvidence.status === 'FAIL') fail(ciEvidence.evidence)
else block(ciEvidence.evidence)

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
