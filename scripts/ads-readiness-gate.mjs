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
const cloudflareWorker = await read('cloudflare/worker.ts')
const cookieConsent = await read('src/components/CookieConsent.tsx')
const publicBoot = await read('public/boot.js')
const marketingConsent = await read('public/marketing-consent.js')
const ga4 = await read('src/lib/ga4.ts')
const metaPixel = await read('src/lib/metaPixel.ts')
const deployEnvGate = await read('scripts/verify-deploy-env.mjs')
const productionWorkflow = await read('.github/workflows/cloudflare-production.yml')
const previewWorkflow = await read('.github/workflows/cloudflare-preview.yml')
const deployWrapper = await read('scripts/deploy-cloudflare.mjs')
const staticHome = await read('public/marketing/index.html')
const staticDiscoveryCss = await read('public/discovery.css')
const staticFontsCss = await read('public/marketing-fonts.css')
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

const csp = cloudflareWorker?.match(/Content-Security-Policy', "([^"]+)"/)?.[1] ?? ''
const scriptSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src')) ?? ''
const scriptSources = scriptSrc.split(/\s+/).slice(1)
const requiredMeasurementHosts = ["'self'", 'https://connect.facebook.net']
if (
  requiredMeasurementHosts.every((host) => scriptSources.includes(host))
  && !scriptSources.some((source) => source === 'https:' || source === 'http:' || source.includes('*'))
  && !scriptSources.includes("'unsafe-inline'")
  && !scriptSources.includes("'unsafe-eval'")
  && !scriptSources.includes('https://www.googletagmanager.com')
  && !scriptSources.includes('https://static.cloudflareinsights.com')
) pass('CSP permits only first-party Google Tag Gateway and the consent-gated Meta Pixel script')
else fail('CSP script-src must permit only first-party Google Tag Gateway and Meta Pixel')

const oneGooglePath =
  cookieConsent?.includes('ensureGoogleTagLoaded')
  && cookieConsent.includes('/metrics/?id=') 
  && !cookieConsent.includes('GTM-P5V9QWQX')
  && !cookieConsent.includes('ensureGtmLoaded')
  && !cookieConsent.includes('ensureCloudflareAnalyticsLoaded')
  && marketingConsent?.includes("var id = 'G-Y3Z19CEEP8'")
  && marketingConsent.includes('/metrics/?id=')
  && !marketingConsent.includes('GTM-P5V9QWQX')
  && !marketingConsent.includes('static.cloudflareinsights.com')
  && publicBoot?.includes("analytics_storage: 'denied'")
  && !publicBoot.includes("gtag('config'")
  && ga4?.includes('hasAnalyticsConsent()')
if (oneGooglePath) pass('one direct Google measurement destination is consent-gated on app and marketing pages')
else fail('Google measurement must use only the direct G-Y3Z19CEEP8 path after analytics consent')

const gatewayBlock = cloudflareWorker?.split('async function proxyGoogleTagGateway')[1]?.split('async function withSecurityHeaders')[0] ?? ''
const privacyMinimizedGateway =
  gatewayBlock.includes("target.hostname = 'fps.goog'")
  && gatewayBlock.includes("X-Gtg-Tag-Id")
  && gatewayBlock.includes("['accept', 'content-type', 'user-agent']")
  && !gatewayBlock.includes("request.headers.get('cookie')")
  && !gatewayBlock.includes("request.headers.get('authorization')")
  && !gatewayBlock.includes('X-Forwarded-For')
  && !gatewayBlock.includes('CF-Connecting-IP')
  && !gatewayBlock.includes('X-Forwarded-Geolocation')
  && !gatewayBlock.includes('X-Forwarded-Country')
if (privacyMinimizedGateway) pass('Google Tag Gateway forwards no client IP, cookies or precise location')
else fail('Google Tag Gateway must not forward client IP or precise location')

const staticPixelConsent =
  cloudflareWorker?.includes('META_PIXEL_ID?: string')
  && cloudflareWorker.includes('env.META_PIXEL_ID')
  && marketingConsent?.includes('function loadMetaPixel()')
  && marketingConsent.includes("if (p.marketing) loadMetaPixel()")
  && marketingConsent.includes('https://connect.facebook.net/en_US/fbevents.js')
  && metaPixel?.includes('hasMarketingConsent()')
  && metaPixel.includes('VITE_META_PIXEL_ID')
  && !metaPixel.includes('user_data')
if (staticPixelConsent) pass('Meta Pixel is marketing-consent gated on static and app routes without user-data payloads')
else fail('Meta Pixel must be consent-gated and must not send user-data payloads')

const pixelDeploymentContract =
  deployEnvGate?.includes('REQUIRE_ADS_TELEMETRY')
  && deployEnvGate.includes('VITE_META_PIXEL_ID')
  && productionWorkflow?.includes("VITE_META_PIXEL_ID: ${{ secrets.META_PIXEL_ID }}")
  && productionWorkflow.includes("META_PIXEL_ID: ${{ secrets.META_PIXEL_ID }}")
  && previewWorkflow?.includes("VITE_META_PIXEL_ID: ${{ secrets.META_PIXEL_ID }}")
  && previewWorkflow.includes('--var "META_PIXEL_ID:$META_PIXEL_ID"')
  && deployWrapper?.includes("META_PIXEL_ID:${pixelId}")
if (pixelDeploymentContract) pass('Cloudflare Preview and Production require one verified Pixel ID for SPA and static routes')
else fail('Cloudflare deploy workflows must pass and validate the same Pixel ID for SPA and static routes')

const publicBrandAligned =
  staticHome?.includes('class="brand-wordmark">avenize</span>')
  && staticHome.includes('THE HOME OF HUMAN PROGRESS')
  && !staticHome.includes('brand-symbol')
  && !staticHome.includes('AVENIZE')
  && !staticHome.includes('Avenize')
  && staticFontsCss?.includes('Newsreader Variable')
  && staticFontsCss.includes('Plus Jakarta Sans Variable')
  && staticFontsCss.includes('JetBrains Mono Variable')
  && staticFontsCss.includes('/fonts/')
  && cloudflareWorker?.includes('/marketing-fonts.css')
  && !staticDiscoveryCss.includes('radial-gradient(')
  && !staticDiscoveryCss.includes('linear-gradient(')
  && !staticDiscoveryCss.includes('Hanken Grotesk')
  && !staticDiscoveryCss.includes('font-family:Inter')
if (publicBrandAligned) pass('public landing pages use the approved lowercase wordmark, master line and self-hosted fonts')
else fail('public marketing identity and typography must match the Avenize constitution')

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
const freeRunnerLabels = freeSelfHostedCertification?.match(/runs-on:\s*\[([^\]]+)\]/)?.[1]?.split(',').map((label) => label.trim()) ?? []
const hasDedicatedFreeRunner = ['self-hosted', 'Windows', 'X64', 'avenize-free'].every((label) => freeRunnerLabels.includes(label))
if (hasDedicatedFreeRunner) pass('Full free self-hosted certification workflow targets the documented Windows x64 avenize-free runner')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; release-critical certification uses the hosted fallback until it is restored')
if (process.env.CI) note('This gate is running in GitHub Actions; review the completed workflow conclusion and uploaded artifact as the independent CI evidence')
else block('A successful GitHub Actions execution must be observed before CI evidence can certify release')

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
