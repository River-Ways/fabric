#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn, execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'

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

if (pkg?.includes('"deploy": "npm run deploy:cloudflare"')) pass('Authoritative deploy path is Cloudflare')
else fail('Authoritative deploy path is Cloudflare')

if (wrangler?.includes('"pattern": "app.avenize.com"') && wrangler?.includes('"custom_domain": true')) pass('app.avenize.com is declared as a Cloudflare custom domain')
else fail('app.avenize.com Cloudflare route declaration')

note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

if (cloudflareGate?.includes('VERIFY_CLOUDFLARE_LIVE') && cloudflareGate.includes('cf-mitigated=challenge')) pass('Cloudflare live gate is fail-closed and recognizes external challenge blockers')
else fail('Cloudflare live gate fail-closed behavior')

const workerSecurity = await read('cloudflare/worker.ts')
const metaPixel = await read('src/lib/metaPixel.ts')
const cookieConsent = await read('src/components/CookieConsent.tsx')
const marketingShell = await read('index.html')
const cloudflareConsentContract = await read('tests/frontend/lib/cloudflareConsentContract.test.ts')
const cloudflareAnalyticsEvidence = await read('governance/external-evidence/cloudflare-web-analytics.json')
const gtmMetaPixelEvidenceRaw = await read('governance/external-evidence/gtm-meta-pixel.json')
if (
  workerSecurity?.includes("script-src 'self' https://www.googletagmanager.com https://connect.facebook.net https://static.cloudflareinsights.com/beacon.min.js") &&
  metaPixel?.includes("!id || !hasMarketingConsent()") &&
  metaPixel?.includes("https://connect.facebook.net/en_US/fbevents.js") &&
  metaPixel?.includes("typeof fbq.callMethod === 'function'") &&
  metaPixel?.includes("fbq.push = fbq") &&
  metaPixel?.includes("if (!id || !hasMarketingConsent() || typeof window === 'undefined') return false") &&
  metaPixel?.includes("if (!ensureInit()) return")
) pass('Meta Pixel and Cloudflare Web Analytics script origins are allowed by Worker CSP; Meta Pixel remains marketing-consent gated')
else fail('Ads measurement CSP origins and Meta Pixel consent gate must agree')
let gtmMetaPixelEvidence = null
try { gtmMetaPixelEvidence = JSON.parse(gtmMetaPixelEvidenceRaw || 'null') } catch { /* invalid evidence remains blocked */ }
const gtmEvidenceSourcePaths = [
  'index.html',
  'public/boot.js',
  'src/components/CookieConsent.tsx',
  'src/lib/ga4.ts',
  'src/lib/metaPixel.ts',
  'tests/ux/production-telemetry.spec.ts',
]
const gtmEvidenceHash = createHash('sha256')
let gtmEvidenceSourcesPresent = true
for (const sourcePath of gtmEvidenceSourcePaths) {
  const source = await read(sourcePath)
  if (source === null) {
    gtmEvidenceSourcesPresent = false
    break
  }
  gtmEvidenceHash.update(`${sourcePath}\\0`)
  gtmEvidenceHash.update(source)
  gtmEvidenceHash.update('\\0')
}
const currentGtmSourceSha256 = gtmEvidenceSourcesPresent ? gtmEvidenceHash.digest('hex') : ''
const gtmEvidenceVerifiedAt = Date.parse(gtmMetaPixelEvidence?.verified_at || '')
const gtmEvidenceAgeMs = Date.now() - gtmEvidenceVerifiedAt
const gtmEvidenceChecks = gtmMetaPixelEvidence?.checks || {}
const gtmMetaPixelEvidenceValid =
  gtmMetaPixelEvidence?.container_id === 'GTM-P5V9QWQX' &&
  gtmMetaPixelEvidence?.verification_method === 'production-playwright' &&
  typeof gtmMetaPixelEvidence?.workflow_run_id === 'string' &&
  /^https:\\/\\/github\\.com\\//.test(gtmMetaPixelEvidence?.workflow_run_url || '') &&
  Number.isFinite(gtmEvidenceVerifiedAt) &&
  gtmEvidenceAgeMs >= 0 &&
  gtmEvidenceAgeMs <= 7 * 24 * 60 * 60 * 1000 &&
  gtmEvidenceSourcesPresent &&
  gtmMetaPixelEvidence?.source_sha256 === currentGtmSourceSha256 &&
  gtmEvidenceChecks.pixel_absent_before_consent === true &&
  gtmEvidenceChecks.pixel_present_after_marketing_consent === true &&
  gtmEvidenceChecks.pixel_absent_analytics_only === true &&
  gtmEvidenceChecks.ad_storage_denied_analytics_only === true &&
  gtmEvidenceChecks.ad_user_data_denied_analytics_only === true &&
  gtmEvidenceChecks.ad_personalization_denied_analytics_only === true
if (typeof process.env.VITE_META_PIXEL_ID === 'string' && process.env.VITE_META_PIXEL_ID.trim()) {
  pass('A direct Meta Pixel ID is configured in this build environment')
} else if (gtmMetaPixelEvidenceValid) {
  pass(`Published GTM Meta Pixel consent behavior verified on ${gtmMetaPixelEvidence.verified_at} (workflow ${gtmMetaPixelEvidence.workflow_run_id})`)
} else {
  block('No direct VITE_META_PIXEL_ID or fresh exact-source GTM Meta Pixel evidence is available; run the manual production telemetry workflow or provide the production Pixel ID')
}
let cloudflareAnalyticsConfig = null
try { cloudflareAnalyticsConfig = JSON.parse(cloudflareAnalyticsEvidence || 'null') } catch { /* invalid evidence remains blocked */ }
const evidenceAgeDays = cloudflareAnalyticsConfig?.verified_on
  ? Math.floor((Date.now() - Date.parse(`${cloudflareAnalyticsConfig.verified_on}T00:00:00Z`)) / 86400000)
  : Number.POSITIVE_INFINITY
const cloudflareAnalyticsEvidenceCurrent = Number.isFinite(evidenceAgeDays) && evidenceAgeDays >= 0 && evidenceAgeDays <= 7
const cloudflareAnalyticsConsentSafe =
  cloudflareAnalyticsConfig?.hostname === 'avenize.com' &&
  cloudflareAnalyticsConfig?.site_enabled === true &&
  cloudflareAnalyticsConfig?.zone_rum_status === 'on' &&
  cloudflareAnalyticsConfig?.auto_install === false &&
  cloudflareAnalyticsEvidenceCurrent &&
  cookieConsent?.includes("if (!prefs.analytics || typeof document === 'undefined') return") &&
  cookieConsent?.includes('ensureCloudflareAnalyticsLoaded(restored)') &&
  cookieConsent?.includes('ensureCloudflareAnalyticsLoaded(prefs)') &&
  !marketingShell?.includes('static.cloudflareinsights.com/beacon.min.js') &&
  cloudflareConsentContract?.includes('loads the beacon only through the analytics-consent guard')
if (cloudflareAnalyticsConsentSafe) {
  pass(`Cloudflare Web Analytics auto-install is disabled and the manual beacon is analytics-consent gated (account evidence verified ${cloudflareAnalyticsConfig.verified_on})`)
} else {
  block('Cloudflare Web Analytics requires current account evidence showing auto-install disabled, zone RUM enabled, and the manual beacon gated by analytics consent')
}

const preSignupFlow = await read('src/components/PreSignupFlow.tsx')
const landingCanonical = await read('src/pages/LandingCanonical.tsx')
const marketingSmoke = await read('scripts/marketing-smoke.mjs')
if (
  preSignupFlow?.includes('trackStartOnboarding()') &&
  preSignupFlow?.includes('trackPreSignupComplete(industry, teamSize, firstWin)') &&
  preSignupFlow?.includes("avenize_pre_signup") &&
  preSignupFlow?.includes("/signup?from=marketing-onboarding") &&
  landingCanonical?.includes('<PreSignupFlow open={preSignupOpen}') &&
  marketingSmoke?.includes('persisted handoff verified')
) pass('Marketing pre-signup journey captures consent-gated Meta funnel events and persists qualified context into signup')
else fail('Marketing pre-signup funnel and attribution handoff must remain wired end-to-end')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')

if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')

if (process.env.AVENIZE_CLOUDFLARE_BUILD === '1') {
  pass('Release gates are executing in the branch-scoped Cloudflare Workers Build without a GitHub or self-hosted runner')
} else if (process.env.CI) {
  note('CI environment detected; retain the originating platform run as independent execution evidence')
} else {
  note('Execution evidence must come from the no-runner Cloudflare Build or exact-SHA local certification path')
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
const localCertification = await read('scripts/certify-local.ps1')
const windowsLocalCertificationReady = Boolean(
  localCertification?.includes('Invoke-RequiredNative -Name "git" -Arguments @("fetch"') &&
  localCertification?.includes('(git rev-parse HEAD)') &&
  localCertification?.includes('.local-audit')
)
const cloudflareBuild = process.env.AVENIZE_CLOUDFLARE_BUILD === '1'
function gitValue(args) {
  try {
    return execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim()
  } catch {
    return ''
  }
}
const cloudflareCommit = cloudflareBuild ? gitValue(['rev-parse', 'HEAD']) : ''
const cloudflareTree = cloudflareBuild ? gitValue(['rev-parse', 'HEAD^{tree}']) : ''
const cloudflareExactShaReady =
  /^[0-9a-f]{40}$/i.test(cloudflareCommit) &&
  /^[0-9a-f]{40}$/i.test(cloudflareTree)

if (cloudflareExactShaReady) {
  pass(`No-runner exact-SHA Cloudflare certification path: ${cloudflareCommit} (tree ${cloudflareTree})`)
} else if (windowsLocalCertificationReady) {
  pass('No-runner exact-SHA Windows certification path is available and records local evidence')
} else {
  fail('No-runner exact-SHA certification path requires a pinned Cloudflare build identity or the verified Windows local certification script')
}
if (process.env.AVENIZE_CLOUDFLARE_BUILD === '1') {
  pass('Current branch source, test and build gates are running in Cloudflare Workers Builds')
} else {
  note('A successful Cloudflare Workers Build or exact-SHA local certification result must be retained as independent execution evidence')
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
