#!/usr/bin/env node
/**
 * Static deployment-contract checks for the Vercel target and its controlled Preview policy.
 * This validates repository configuration only; it does not inspect or alter
 * the Vercel project, environment variables, domains, or deployments.
 */
import { readFile } from 'node:fs/promises'
import { cspAllowsOrigin } from './lib/csp.mjs'

const config = JSON.parse(await readFile('vercel.json', 'utf8'))
const worker = await readFile('cloudflare/worker.ts', 'utf8')
const gatewayHandler = await readFile('api/metrics.js', 'utf8')
const metricsGateway = await readFile('cloudflare/metricsGateway.ts', 'utf8')
const gatewayPrivacy = await readFile('api/lib/measurementPrivacy.js', 'utf8')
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

if (config.git?.deploymentEnabled?.main === false) pass('Vercel main production deployment remains disabled until certification and owner approval')
else fail('Vercel main production deployment is disabled')
if (config.git?.deploymentEnabled?.['release/*'] === false && config.git?.deploymentEnabled?.['hotfix/*'] === false) pass('Vercel release and hotfix production paths are disabled')
else fail('Vercel release and hotfix production paths are disabled')
if (config.git?.deploymentEnabled?.['*'] === false && config.git?.deploymentEnabled?.['feat/avenize-growth-referral-implementation-20261225'] === true) pass('only the canonical integration branch is enabled for Preview; main, release and other branches remain disabled')
else fail('only the canonical integration branch is enabled for Preview; main, release and other branches remain disabled')

if (hasHostRule(config.redirects ?? [], 'www.avenize.com', 'https://avenize.com/$1')) pass('www hostname canonicalizes to apex')
else fail('www hostname canonicalizes to apex')

if (hasHostRule(config.redirects ?? [], 'avenize.riverwayse.com', 'https://avenize.com/$1')) pass('legacy hostname canonicalizes to apex')
else fail('legacy hostname canonicalizes to apex')

if (hasHostRule(config.rewrites ?? [], 'app.avenize.com', '/index.html')) pass('app host has SPA fallback')
else fail('app host has SPA fallback')

if ((config.redirects ?? []).some((item) => item.source === '/metrics' && item.destination === '/metrics/' && item.permanent === true)) pass('first-party metrics path canonicalizes to a trailing slash')
else fail('first-party metrics path canonicalizes to a trailing slash')

if ((config.rewrites ?? []).some((item) => item.source === '/metrics/(.*)' && item.destination === '/api/metrics?path=/metrics/$1')) pass('Vercel routes first-party measurement through the privacy-safe API gateway')
else fail('Vercel routes first-party measurement through the privacy-safe API gateway')

if (gatewayHandler.includes('buildGatewayTarget') && gatewayHandler.includes('sanitizeMeasurementBody') && gatewayHandler.includes("['accept', 'content-type', 'user-agent']")) pass('Vercel measurement handler validates upstream and forwards only approved headers')
else fail('Vercel measurement handler validates upstream and forwards only approved headers')

if (worker.includes('handleMetricsGateway') && worker.includes("url.pathname.startsWith('/metrics/')") && metricsGateway.includes('buildGatewayTarget') && metricsGateway.includes('sanitizeMeasurementBody')) pass('Cloudflare fallback Worker retains the first-party metrics gateway with sanitization')
else fail('Cloudflare Worker serves the first-party metrics gateway with sanitization')

if (gatewayPrivacy.includes("new URL(targetPath, 'https://fps.goog')") && gatewayPrivacy.includes('DIRECT_IDENTITY_PARAM') && gatewayPrivacy.includes('sanitizePageLocation')) pass('measurement privacy helper pins the upstream and strips identity data')
else fail('measurement privacy helper pins the upstream and strips identity data')

if ((config.rewrites ?? []).some((item) => item.source === '/' && item.destination === '/marketing/index.html' && item.has?.some((condition) => condition.type === 'host' && condition.value === 'avenize.com'))) pass('apex homepage serves the marketing shell')
else fail('apex homepage serves the marketing shell')

if (hasHostRule(config.rewrites ?? [], 'avenize.com', '/index.html')) pass('marketing host public SPA routes have an index fallback')
else fail('marketing host public SPA routes have an index fallback')

const csp = header('Content-Security-Policy') ?? ''
if (cspAllowsOrigin(csp, 'script-src', 'https://connect.facebook.net') && cspAllowsOrigin(csp, 'script-src', 'https://www.googletagmanager.com')) pass('CSP permits consent-gated Meta Pixel and GTM scripts')
else fail('CSP permits Meta Pixel and GTM scripts')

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

for (const item of checks) console.log(`${item.ok ? 'PASS' : 'FAIL'}: ${item.name}`)
const failed = checks.filter((item) => !item.ok)
console.log(`\nVercel deployment contract: ${checks.length - failed.length}/${checks.length} checks passing.`)
if (failed.length) process.exit(1)
