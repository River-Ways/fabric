#!/usr/bin/env node
/**
 * Static deployment-contract checks for the Vercel production target.
 * This validates repository configuration only; it does not inspect or alter
 * the Vercel project, environment variables, domains, or deployments.
 */
import { readFile } from 'node:fs/promises'
import { cspAllowsOrigin, cspContainsOrigin } from './lib/csp.mjs'

const config = JSON.parse(await readFile('vercel.json', 'utf8'))
const gatewayHandler = await readFile('api/metrics.js', 'utf8')
const gatewayPrivacy = await readFile('api/lib/measurementPrivacy.js', 'utf8')
const marketingShell = await readFile('scripts/normalize-marketing-shells.mjs', 'utf8')
const cookieConsent = await readFile('src/components/CookieConsent.tsx', 'utf8')
const notificationBell = await readFile('src/components/NotificationBell.tsx', 'utf8')
const governanceExport = await readFile('src/lib/governance.ts', 'utf8')
const publicMarketing = await readFile('public/marketing/index.html', 'utf8')
const publicDownload = await readFile('public/download/index.html', 'utf8')
const publicDeleteAccount = await readFile('public/delete-account.html', 'utf8')
const checks = []
const pass = (name) => checks.push({ name, ok: true })
const fail = (name) => checks.push({ name, ok: false })
const allHeaders = (config.headers ?? []).flatMap((entry) => entry.headers ?? [])
const header = (name) => allHeaders.find((item) => item.key.toLowerCase() === name.toLowerCase())?.value
const hasHostRule = (items, host, destination) => items.some((item) =>
  item.has?.some((condition) => condition.type === 'host' && condition.value === host) &&
  (!destination || item.destination === destination)
)

if (config.framework === 'vite' && config.outputDirectory === 'dist') pass('Vite build output is dist')
else fail('Vite framework and dist output are configured')

if (config.buildCommand === 'npm run build' && config.installCommand === 'npm ci') pass('Reproducible npm install/build commands are configured')
else fail('npm ci and npm run build are configured')

if (config.git?.deploymentEnabled?.main === true) pass('main is enabled for production Git deployment')
else fail('main is enabled for production Git deployment')

if (hasHostRule(config.redirects ?? [], 'www.avenize.com', 'https://avenize.com/$1')) pass('www hostname canonicalizes to apex')
else fail('www hostname canonicalizes to apex')

if (hasHostRule(config.redirects ?? [], 'avenize.riverwayse.com', 'https://avenize.com/$1')) pass('legacy hostname canonicalizes to apex')
else fail('legacy hostname canonicalizes to apex')

if (hasHostRule(config.rewrites ?? [], 'app.avenize.com', '/index.html')) pass('app host has SPA fallback')
else fail('app host has SPA fallback')

const previewHostPattern = 'fabric-[a-z0-9-]+\\.vercel\\.app'
if (hasHostRule(config.redirects ?? [], previewHostPattern, '/app')) pass('generated Vercel app previews open at /app')
else fail('generated Vercel app previews must open at /app')
if ((config.rewrites ?? []).some((item) =>
  item.source === '/(app|login|signup|forgot-password|update-password|onboarding|auth/callback)(.*)' &&
  item.has?.some((condition) => condition.type === 'host' && condition.value === previewHostPattern) &&
  item.destination === '/index.html')) pass('generated Vercel app previews have auth-route SPA fallback')
else fail('generated Vercel app previews must have auth-route SPA fallback')

const publicBoot = await readFile('public/boot.js', 'utf8')
if (publicBoot.includes('isVercelAppHost') && publicBoot.includes('fabric-[a-z0-9-]+\\\\.vercel\\\\.app')) pass('preview app shell bootstraps as an app host without registering marketing behavior')
else fail('preview app host must bootstrap the app shell')

if ((config.redirects ?? []).some((item) => item.source === '/metrics' && item.destination === '/metrics/' && item.permanent === true)) pass('first-party metrics path canonicalizes to a trailing slash')
else fail('first-party metrics path canonicalizes to a trailing slash')

if ((config.rewrites ?? []).some((item) => item.source === '/metrics/(.*)' && item.destination === '/api/metrics?path=/metrics/$1')) pass('first-party metrics gateway routes to the Vercel function')
else fail('first-party metrics gateway routes to the Vercel function')

if (gatewayHandler.includes('buildGatewayTarget') && gatewayHandler.includes('sanitizeMeasurementBody')) pass('Vercel gateway validates and sanitizes forwarded measurement data')
else fail('Vercel gateway validates and sanitizes forwarded measurement data')

if (gatewayPrivacy.includes("new URL(targetPath, 'https://fps.goog')") && gatewayPrivacy.includes('DIRECT_IDENTITY_PARAM') && gatewayPrivacy.includes('sanitizePageLocation')) pass('measurement privacy helper pins the upstream and strips identity data')
else fail('measurement privacy helper pins the upstream and strips identity data')

if ((config.rewrites ?? []).some((item) => item.source === '/' && item.destination === '/marketing/index.html' && item.has?.some((condition) => condition.type === 'host' && condition.value === 'avenize.com'))) pass('apex homepage serves the marketing shell')
else fail('apex homepage serves the marketing shell')

if (hasHostRule(config.rewrites ?? [], 'avenize.com', '/index.html')) pass('marketing host public SPA routes have an index fallback')
else fail('marketing host public SPA routes have an index fallback')

const csp = header('Content-Security-Policy') ?? ''
if (cspAllowsOrigin(csp, 'script-src', 'https://connect.facebook.net') && !cspContainsOrigin(csp, 'script-src', 'https://www.googletagmanager.com') && !cspContainsOrigin(csp, 'script-src', 'https://static.cloudflareinsights.com')) pass('CSP permits consent-gated Meta Pixel and excludes direct GTM/Cloudflare analytics')
else fail('CSP must permit Meta Pixel but exclude direct GTM and Cloudflare analytics')

const scriptSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('script-src ')) ?? ''
const scriptSources = scriptSrc.split(/\s+/).slice(1)
const styleSrc = csp.split(';').map((part) => part.trim()).find((part) => part.startsWith('style-src ')) ?? ''
if (scriptSrc && !scriptSources.some((source) => source === 'https:' || source === 'http:' || source === '*' || source.includes('*')) && !scriptSrc.includes("'unsafe-inline'") && !scriptSrc.includes("'unsafe-eval'")) pass('script-src blocks inline scripts and eval')
else fail('script-src blocks inline scripts and eval')
if (styleSrc && !styleSrc.includes("'unsafe-inline'")) pass('style-src does not permit inline style blocks')
else fail('style-src does not permit inline style blocks')

if (header('Strict-Transport-Security')?.includes('max-age=63072000')) pass('HSTS is configured')
else fail('HSTS is configured')

if (header('X-Content-Type-Options') === 'nosniff' && header('X-Frame-Options') === 'DENY') pass('baseline browser security headers are configured')
else fail('baseline browser security headers are configured')

if ((config.headers ?? []).some((entry) => entry.source === '/assets/(.*)' && entry.headers?.some((item) => item.key === 'Cache-Control' && item.value.includes('immutable')))) pass('content-hashed assets receive immutable caching')
else fail('content-hashed assets receive immutable caching')

if ((config.headers ?? []).some((entry) => entry.source === '/sw.js' && entry.headers?.some((item) => item.key === 'Service-Worker-Allowed' && item.value === '/'))) pass('service worker scope and revalidation are configured')
else fail('service worker scope and revalidation are configured')

if ((config.headers ?? []).some((entry) => entry.source === '/app(.*)' && entry.headers?.some((item) => item.key === 'X-Robots-Tag' && item.value.includes('noindex')))) pass('authenticated app routes are excluded from indexing')
else fail('authenticated app routes are excluded from indexing')

if (marketingShell.includes('normalizeStandaloneConsent') && marketingShell.includes('dist/download/index.html') && marketingShell.includes('dist/delete-account.html')) pass('standalone public pages receive consent metadata and controls')
else fail('standalone public pages receive consent metadata and controls')

if (!cookieConsent.includes('<style>') && !notificationBell.includes('<style>') && !governanceExport.includes('<style>') && !publicMarketing.includes('<script>') && !publicMarketing.includes('<style>') && publicMarketing.includes('/marketing-home.js') && !publicDownload.includes('<script>') && !publicDownload.includes('<style>') && publicDownload.includes('/download.js') && publicDownload.includes('/download.css') && !publicDeleteAccount.includes('<style>') && !publicDeleteAccount.includes('<script>') && publicDeleteAccount.includes('/delete-account.css')) pass('app and public HTML use external scripts/styles compatible with strict CSP')
else fail('app and public HTML must not contain inline script/style blocks under strict CSP')
for (const item of checks) console.log(`${item.ok ? 'PASS' : 'FAIL'}: ${item.name}`)
const failed = checks.filter((item) => !item.ok)
console.log(`\nVercel deployment contract: ${checks.length - failed.length}/${checks.length} checks passing.`)
if (failed.length) process.exit(1)
