import fs from 'node:fs'
import { cspAllowsOrigin } from '../lib/csp.mjs'

const required = [
  'package-lock.json',
  'docs/security/ASAL-5.md',
  'docs/security/ASAL-5-CONTROL-MATRIX.md',
  'docs/security/THREAT_MODEL_ASAL5.md',
  'docs/security/AI_SECURITY_CONSTITUTION.md',
  'docs/security/STORAGE_SECURITY.md',
  'docs/security/INCIDENT_RESPONSE_RUNBOOK.md',
  'docs/security/DISASTER_RECOVERY_RUNBOOK.md',
  'supabase/security/SECURITY_DEFINER_INVENTORY.md',
  '.github/workflows/asal5-security.yml',
]
const failures = []
for (const file of required) if (!fs.existsSync(file)) failures.push('missing ' + file)

const pkg = JSON.parse(fs.readFileSync('package.json','utf8'))
for (const key of ['security:asal5','security:secrets','security:production']) {
  if (!pkg.scripts?.[key]) failures.push('missing npm script ' + key)
}

// Cloudflare Worker is the authoritative production target. Vercel remains a
// non-authoritative build/preview surface, so both configurations must retain
// security headers while Vercel production deployment stays disabled.
const workerText = fs.readFileSync('cloudflare/worker.ts', 'utf8')
if (!/Strict-Transport-Security/.test(workerText)) failures.push('cloudflare/worker.ts: HSTS missing')
if (!/Content-Security-Policy/.test(workerText)) failures.push('cloudflare/worker.ts: CSP missing')
if (/script-src[^;]*unsafe-inline/.test(workerText)) failures.push('cloudflare/worker.ts: script-src still permits unsafe-inline')
if (!/X-Content-Type-Options/.test(workerText)) failures.push('cloudflare/worker.ts: nosniff missing')
if (!/X-Frame-Options/.test(workerText)) failures.push('cloudflare/worker.ts: frame protection missing')

const vercel = JSON.parse(fs.readFileSync('vercel.json', 'utf8'))
if (vercel.git?.deploymentEnabled?.main !== false) failures.push('vercel.json: Vercel main production deployment must be disabled')
if (vercel.git?.deploymentEnabled?.['release/*'] !== false || vercel.git?.deploymentEnabled?.['hotfix/*'] !== false) failures.push('vercel.json: Vercel release and hotfix production deployment must be disabled')
if (vercel.git?.deploymentEnabled?.['*'] !== false) failures.push('vercel.json: Vercel deployments must remain disabled until an isolated preview backend exists')

const wrangler = fs.readFileSync('wrangler.jsonc', 'utf8')
if (!wrangler.includes('"name": "avenize"') || !wrangler.includes('"main": "./cloudflare/worker.ts"')) failures.push('wrangler.jsonc: authoritative Avenize Worker entrypoint missing')
if (!wrangler.includes('"workers_dev": false') || !wrangler.includes('"pattern": "avenize.com"') || !wrangler.includes('"pattern": "app.avenize.com"') || (wrangler.match(/"custom_domain": true/g) ?? []).length < 2) failures.push('wrangler.jsonc: apex and app custom-domain routes must remain attached')
if (!wrangler.includes('"binding": "ASSETS"') || !wrangler.includes('"directory": "./dist"')) failures.push('wrangler.jsonc: built static asset binding missing')
if (!Array.isArray(vercel.headers) || !vercel.headers.length) failures.push('vercel.json: preview security headers missing')
const vercelHeaders = vercel.headers?.flatMap(entry => entry.headers ?? []) ?? []
const getVercelHeader = name => vercelHeaders.find(item => item.key.toLowerCase() === name.toLowerCase())?.value ?? ''
const vercelCsp = getVercelHeader('Content-Security-Policy')
for (const [name, value] of [
  ['Strict-Transport-Security', 'max-age=63072000'],
  ['X-Content-Type-Options', 'nosniff'],
  ['X-Frame-Options', 'DENY'],
]) {
  if (!getVercelHeader(name).includes(value)) failures.push(`vercel.json: ${name} policy missing or incorrect`)
}
if (!cspAllowsOrigin(vercelCsp, 'script-src', 'https://connect.facebook.net')) failures.push('vercel.json: preview CSP does not permit the consent-gated Meta Pixel script')
if (/script-src[^;]*unsafe-inline/.test(vercelCsp)) failures.push('vercel.json: preview script-src still permits unsafe-inline')

const index = fs.readFileSync('index.html','utf8')
if (/<script(?![^>]*\bsrc\s*=)(?![^>]*type=["']application\/ld\+json["'])[^>]*>[\s\S]*?<\/script>/i.test(index)) failures.push('index.html: executable inline script remains')
if (/<style[\s>]/i.test(index)) failures.push('index.html: inline style remains')
if (/document\.cookie/.test(index)) failures.push('index.html: document.cookie usage')

const migrationFiles = fs.existsSync('supabase/migrations')
  ? fs.readdirSync('supabase/migrations').filter(x => x.includes('asal5_security_surface'))
  : []
if (!migrationFiles.length) failures.push('ASAL-5 database security-surface migration missing')

if (failures.length) {
  console.error(failures.map(x => 'FAIL ' + x).join('\n'))
  process.exit(1)
}
console.log('ASAL-5 static security gate PASS')
