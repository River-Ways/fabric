#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { access } from 'node:fs/promises'
import { spawn } from 'node:child_process'
import { cspAllowsOrigin, cspContainsOrigin } from './lib/csp.mjs'

const checks = []
function pass(label) { checks.push({ status: 'PASS', label }) }
function fail(label) { checks.push({ status: 'FAIL', label }) }
function block(label) { checks.push({ status: 'BLOCKED', label }) }
function note(label) { checks.push({ status: 'NOTE', label }) }
async function exists(path) { try { await access(path); return true } catch { return false } }
async function read(path) { try { return await readFile(path, 'utf8') } catch { return null } }
async function runCode(command, args, env) {
  return await new Promise((resolve) => {
    const child = spawn(command, args, { stdio: 'pipe', shell: false, env: { ...process.env, ...env } })
    child.on('close', (code) => resolve(code ?? 1))
    child.on('error', () => resolve(127))
  })
}

const pkgText = await read('package.json')
const pkg = pkgText ? JSON.parse(pkgText) : null
if (pkg?.scripts?.['verify:dependency-audit']?.includes('npm audit --omit=dev --audit-level=high') &&
    pkg?.scripts?.build?.includes('npm run verify:dependency-audit')) {
  pass('Production dependency audit blocks high and critical npm advisories in deployment builds')
} else {
  fail('Deployment builds must audit production dependencies for high and critical advisories')
}
const vercelText = await read('vercel.json')
const vercel = vercelText ? JSON.parse(vercelText) : null
const vercelContract = await read('scripts/verify-vercel-config.mjs')
const vercelLiveGate = await read('scripts/verify-vercel-production.mjs')
const vercelArtifact = await read('scripts/verify-vercel-artifact.mjs')
const cloudflareGate = await read('scripts/verify-cloudflare-production.mjs')
const cloudflareBuildGate = await read('scripts/verify-cloudflare-build.mjs')
const cloudflareWorker = await read('cloudflare/worker.ts')
const cloudflareProduction = await read('.github/workflows/cloudflare-production.yml')
const cloudflarePreview = await read('.github/workflows/cloudflare-preview.yml')
const deployWrapper = await read('scripts/deploy-cloudflare.mjs')
const cookieConsent = await read('src/components/CookieConsent.tsx')
const notificationBell = await read('src/components/NotificationBell.tsx')
const governanceExport = await read('src/lib/governance.ts')
const publicMarketing = await read('public/marketing/index.html')
const publicDownload = await read('public/download/index.html')
const publicDeleteAccount = await read('public/delete-account.html')
const publicBoot = await read('public/boot.js')
const marketingConsent = await read('public/marketing-consent.js')
const marketingShell = await read('scripts/normalize-marketing-shells.mjs')
const ga4 = await read('src/lib/ga4.ts')
const metaPixel = await read('src/lib/metaPixel.ts')
const deployEnvGate = await read('scripts/verify-deploy-env.mjs')
const vercelGateway = await read('api/metrics.js')
const gatewayPrivacy = await read('api/lib/measurementPrivacy.js')
const passwordSecurity = await read('src/lib/passwordSecurity.ts')
const passwordSecurityTest = await read('tests/frontend/lib/passwordSecurity.test.ts')
const runnerSmoke = await read('.github/workflows/runner-smoke.yml')

if (pkg?.scripts?.deploy === 'vercel deploy --prod') pass('Vercel is the authoritative deployment command')
else fail('Vercel must be the authoritative deployment command')
if (vercel?.git?.deploymentEnabled?.main === true && vercelContract?.includes('main is enabled for production Git deployment')) pass('Vercel main-branch Git deployment is enabled and statically verified')
else fail('Vercel main-branch production Git deployment contract')
if (vercelLiveGate?.includes('VERIFY_VERCEL_LIVE') && vercelLiveGate.includes('GOOGLE_TAG_ID') && vercelArtifact?.includes('placeholderRefs')) pass('Vercel has live-host and post-build artifact verification')
else fail('Vercel live-host and artifact verification')
if (pkg?.scripts?.['deploy:cloudflare']?.includes('deploy-cloudflare.mjs') && deployWrapper?.includes('META_PIXEL_ID') && deployWrapper.includes('PROMOTE') && deployWrapper.includes('--var')) note('Cloudflare remains an explicit, Pixel-configured fallback; it is not the primary deploy target')
else fail('Cloudflare fallback deploy wrapper and Pixel binding')
note('Native Android/iOS store readiness and signed mobile releases are deferred and are not web paid-acquisition blockers')

const csp = vercel?.headers?.flatMap((entry) => entry.headers ?? []).find((item) => item.key.toLowerCase() === 'content-security-policy')?.value ?? ''
const scriptSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src ')) ?? ''
const scriptSources = scriptSrc.split(/\s+/).slice(1)
const styleSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('style-src ')) ?? ''
if (scriptSources.includes("'self'") && cspAllowsOrigin(csp, 'script-src', 'https://connect.facebook.net') &&
    !cspContainsOrigin(csp, 'script-src', 'https://www.googletagmanager.com') && !cspContainsOrigin(csp, 'script-src', 'https://static.cloudflareinsights.com') &&
    !scriptSources.some((source) => source === 'https:' || source === 'http:' || source === 'data:' || source === 'blob:' || source === '*' || source.includes('*')) &&
    !scriptSources.includes("'unsafe-inline'") && !scriptSources.includes("'unsafe-eval'"))
  pass('Vercel CSP permits consent-gated Meta Pixel and excludes direct GTM/Cloudflare analytics')
else fail('Vercel CSP script-src must permit Meta Pixel only, not direct GTM or broad script sources')
if (styleSrc && !styleSrc.includes("'unsafe-inline'")) pass('Vercel CSP blocks inline style blocks')
else fail('Vercel CSP style-src must not permit inline style blocks')

const workerCsp = cloudflareWorker?.match(/headers\.set\('Content-Security-Policy',\s*"([^"]+)"/)?.[1] ?? ''
const workerScriptSrc = workerCsp.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src ')) ?? ''
const workerScriptSources = workerScriptSrc.split(/\s+/).slice(1)
const workerStyleSrc = workerCsp.split(';').map((part) => part.trim()).find((part) => part.startsWith('style-src ')) ?? ''
if (cspAllowsOrigin(workerCsp, 'script-src', 'https://connect.facebook.net') &&
    !cspContainsOrigin(workerCsp, 'script-src', 'https://www.googletagmanager.com') &&
    !cspContainsOrigin(workerCsp, 'script-src', 'https://static.cloudflareinsights.com') &&
    !workerScriptSources.some((source) => source === 'https:' || source === 'http:' || source === 'data:' || source === 'blob:' || source === '*' || source.includes('*')) &&
    !workerScriptSrc.includes("'unsafe-inline'") && !workerScriptSrc.includes("'unsafe-eval'") &&
    workerStyleSrc && !workerStyleSrc.includes("'unsafe-inline'")) pass('Cloudflare fallback CSP matches the strict consent-gated script/style policy')
else fail('Cloudflare fallback CSP must exclude GTM, broad sources and inline script/style')

const oneGooglePath = cookieConsent?.includes('ensureGoogleTagLoaded') && cookieConsent.includes('/metrics/?id=') &&
  !cookieConsent.includes('GTM-P5V9QWQX') && !cookieConsent.includes('ensureGtmLoaded') &&
  !cookieConsent.includes('ensureCloudflareAnalyticsLoaded') && marketingConsent?.includes("var id = 'G-Y3Z19CEEP8'") &&
  marketingConsent.includes('/metrics/?id=') && !marketingConsent.includes('GTM-P5V9QWQX') &&
  !marketingConsent.includes('static.cloudflareinsights.com') && publicBoot?.includes("analytics_storage: 'denied'") &&
  !publicBoot.includes("gtag('config'") && ga4?.includes('hasAnalyticsConsent()')
if (oneGooglePath) pass('one first-party Google measurement path is consent-gated on app and marketing pages')
else fail('Google measurement must use only the first-party /metrics path after analytics consent')

const gatewayPrivacySafe = vercelGateway?.includes("['accept', 'content-type', 'user-agent']") &&
  vercelGateway.includes('buildGatewayTarget') && vercelGateway.includes('sanitizeMeasurementBody') &&
  gatewayPrivacy?.includes("new URL(targetPath, 'https://fps.goog')") && gatewayPrivacy.includes('DIRECT_IDENTITY_PARAM') &&
  gatewayPrivacy.includes('sanitizePageLocation') && cloudflareWorker?.includes("target.hostname = 'fps.goog'") &&
  cloudflareWorker.includes("for (const name of ['accept', 'content-type', 'user-agent'])")
if (gatewayPrivacySafe) pass('Vercel and Cloudflare gateways pin Google upstream and forward only a small header allowlist')
else fail('First-party Google gateways must validate origin and minimize forwarded data')

const cspCompatibleMarkup = !cookieConsent?.includes('<style>') && !notificationBell?.includes('<style>') && !governanceExport?.includes('<style>') && !publicMarketing?.includes('<script>') && !publicMarketing?.includes('<style>') && !publicDownload?.includes('<script>') && !publicDownload?.includes('<style>') && !publicDeleteAccount?.includes('<script>') && !publicDeleteAccount?.includes('<style>')
if (cspCompatibleMarkup) pass('React and public pages contain no inline script/style blocks under strict CSP')
else fail('Remove inline script/style blocks from React and public pages before CSP certification')

const staticPixelConsent = cloudflareWorker?.includes('META_PIXEL_ID?: string') && cloudflareWorker.includes('env.META_PIXEL_ID') &&
  marketingConsent?.includes('function loadMetaPixel()') && marketingConsent.includes('if (p.marketing) loadMetaPixel()') &&
  marketingConsent.includes('https://connect.facebook.net/en_US/fbevents.js') && marketingShell?.includes("'dist/marketing'") &&
  marketingShell.includes('/marketing-consent.js') && marketingShell.includes('/marketing-consent.css') &&
  marketingShell.includes('meta-pixel-id') && marketingShell.includes('normalizeStandaloneConsent') && publicMarketing?.includes('/marketing-home.js') && publicDownload?.includes('/download.js') && publicDownload.includes('/download.css') && publicDeleteAccount?.includes('/delete-account.css') && metaPixel?.includes('hasMarketingConsent()') &&
  metaPixel.includes('VITE_META_PIXEL_ID') && !metaPixel.includes('user_data')
if (staticPixelConsent) pass('Meta Pixel is marketing-consent gated on static and app routes without user-data payloads')
else fail('Meta Pixel must be consent-gated and must not send user-data payloads')

const cloudflareArtifactContract = cloudflareBuildGate?.includes('STATIC_CONSENT_PAGES') && cloudflareBuildGate.includes('VITE_META_PIXEL_ID') && cloudflareBuildGate.includes('/marketing-consent.js') && cloudflareBuildGate.includes('bundle.files')
if (cloudflareArtifactContract) pass('Cloudflare fallback artifact also verifies consent controls and configured Pixel ID')
else fail('Cloudflare fallback artifact must verify consent controls and configured Pixel ID')

const pixelDeploymentContract = deployEnvGate?.includes('REQUIRE_ADS') && deployEnvGate.includes('VITE_META_PIXEL_ID') &&
  deployEnvGate.includes("process.env.VERCEL === '1'") && vercelArtifact?.includes('includes(pixelId)') &&
  cloudflareProduction?.includes('META_PIXEL_ID: ${{ secrets.META_PIXEL_ID }}') &&
  cloudflarePreview?.includes('workflow_dispatch') && cloudflarePreview.includes('META_PIXEL_ID')
if (pixelDeploymentContract) pass('Vercel build and manual Cloudflare fallback require the same configured Pixel ID')
else fail('Pixel ID must be enforced in Vercel builds and Cloudflare fallback')

if (await exists('scripts/localization-catalog-gate.mjs')) pass('Localization catalog gate exists')
else fail('Localization catalog gate')
if (await exists('scripts/localization-format-gate.mjs')) pass('Localization formatting gate exists')
else fail('Localization formatting gate')
if (process.env.CI) note('CI environment detected; run the repository test/build gates through the CI runner')
else note('CI runner evidence is external; this gate does not substitute for CI')

if (process.env.ADS_SKIP_LIVE === '1') block('Live Vercel HTTP/authentication verification was skipped (ADS_SKIP_LIVE=1)')
else {
  const liveCode = await runCode('node', ['scripts/verify-vercel-production.mjs'], { VERIFY_VERCEL_LIVE: '1' })
  if (liveCode === 0) pass('Live Vercel HTTP, routes, security headers and measurement gateway pass')
  else if (liveCode === 2) block('Live Vercel verification is externally blocked by the current DNS/edge path')
  else fail('Live Vercel HTTP verification failed')
}
block('A real production payment transaction lifecycle and revenue attribution must be verified end-to-end')
note('Android/iOS signed artifacts and real-device acceptance are explicitly deferred from web paid-acquisition closeout')

if (passwordSecurity?.includes('api.pwnedpasswords.com/range/') && passwordSecurity.includes('Only the first 5 characters') && passwordSecurityTest?.includes('fails closed')) {
  pass('Compensating compromised-password control is implemented with HIBP k-anonymity and fail-closed tests')
  note('Supabase-native leaked-password protection is unavailable on the current plan; the application-layer control is active')
} else block('A verified compromised-password control is required before acquisition certification')

const freeCiProof = await read('.github/workflows/free-ci-proof.yml')
const freeSelfHostedCertification = await read('.github/workflows/free-self-hosted-certification.yml')
const runnerTargetsHostedFallback = runnerSmoke?.includes('runs-on: ubuntu-24.04')
const runnerProofTargetsHostedFallback = freeCiProof?.includes('runs-on: ubuntu-24.04')
const runnerTargetsFree = runnerSmoke?.includes('runs-on: [self-hosted, avenize-free]')
const runnerTargetsFreeProof = freeCiProof?.includes('runs-on: [self-hosted, avenize-free]')
if ((runnerTargetsHostedFallback && runnerProofTargetsHostedFallback) || (runnerTargetsFree && runnerTargetsFreeProof)) pass('Release-critical CI has an executable runner path')
else fail('Release-critical CI runner wiring')
const freeRunnerLabels = freeSelfHostedCertification?.match(/runs-on:\s*\[([^\]]+)\]/)?.[1]?.split(',').map((label) => label.trim()) ?? []
const hasDedicatedFreeRunner = ['self-hosted', 'Windows', 'X64', 'avenize-free'].every((label) => freeRunnerLabels.includes(label))
if (hasDedicatedFreeRunner) pass('Full free self-hosted certification workflow targets the documented Windows x64 runner')
else fail('Full free self-hosted certification workflow wiring')
note('The dedicated avenize-free runner remains a separate infrastructure repair item; hosted CI is the release-critical fallback')

if (process.env.CI) note('This gate is running in GitHub Actions; review the completed workflow and evidence artifact')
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
const consentTestCommand = pkg?.scripts?.['test:consent'] ?? ''
const consentPixelTest = await read('tests/frontend/lib/metaPixel.test.ts')
const consentAnalyticsTest = await read('tests/frontend/lib/ga4.test.ts')
const paymentConversionTest = await read('tests/frontend/lib/payments.test.ts')
if (consentTestCommand.includes('metaPixel.test.ts') && consentTestCommand.includes('ga4.test.ts') && consentTestCommand.includes('payments.test.ts') &&
    consentPixelTest?.includes('does not bootstrap before marketing consent') &&
    consentPixelTest.includes('Purchase consent boundary') &&
    consentAnalyticsTest?.includes('does not queue events before analytics consent') &&
    paymentConversionTest?.includes('retries Meta Purchase after a later consent grant') &&
    paymentConversionTest.includes('does not emit purchase or settlement events for pending or failed verdicts')) {
  pass('Meta Pixel, GA4 and verified-payment conversion tests are included in every deployment build')
} else {
  fail('Consent and verified-payment conversion tests must be included in the deployment build')
}

const hardFails = checks.filter((item) => item.status === 'FAIL')
const blockers = checks.filter((item) => item.status === 'BLOCKED')
console.log(JSON.stringify({
  gate: 'AVENIZE_ADS_READINESS',
  decision: hardFails.length ? 'NO-GO: SOURCE GATE FAILURE' : 'NO-GO: EXTERNAL EVIDENCE REQUIRED',
  checks,
  summary: { passed: checks.filter((item) => item.status === 'PASS').length, failed: hardFails.length, blocked: blockers.length, notes: checks.filter((item) => item.status === 'NOTE').length },
}, null, 2))
process.exitCode = hardFails.length ? 1 : 2
