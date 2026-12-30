import fs from 'node:fs'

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

// The current production origin remains the Cloudflare Worker until a guarded
// Vercel promotion is separately approved. Vercel Preview is nevertheless an
// independent serving plane and must enforce equivalent security boundaries;
// keeping its header policy is not evidence that production has moved.
const workerText = fs.readFileSync('cloudflare/worker.ts', 'utf8')
if (!/Strict-Transport-Security/.test(workerText)) failures.push('cloudflare/worker.ts: HSTS missing')
if (!/Content-Security-Policy/.test(workerText)) failures.push('cloudflare/worker.ts: CSP missing')
if (/script-src[^;]*unsafe-inline/.test(workerText)) failures.push('cloudflare/worker.ts: script-src still permits unsafe-inline')
if (!/X-Content-Type-Options/.test(workerText)) failures.push('cloudflare/worker.ts: nosniff missing')
if (!/X-Frame-Options/.test(workerText)) failures.push('cloudflare/worker.ts: frame protection missing')

const vercelConfig = JSON.parse(fs.readFileSync('vercel.json', 'utf8'))
if (vercelConfig.git?.deploymentEnabled?.main !== false) failures.push('vercel.json: automatic main deployment must stay disabled')
const headerRules = vercelConfig.headers ?? []
const globalRule = headerRules.find(rule => rule.source === '/(.*)' && !rule.has)
const globalHeaders = new Map((globalRule?.headers ?? []).map(header => [header.key.toLowerCase(), header.value]))
for (const name of ['strict-transport-security', 'x-content-type-options', 'x-frame-options', 'referrer-policy', 'cross-origin-opener-policy', 'cross-origin-resource-policy', 'permissions-policy', 'content-security-policy']) {
  if (!globalHeaders.get(name)) failures.push(`vercel.json: Preview global response policy missing ${name}`)
}
const csp = globalHeaders.get('content-security-policy') ?? ''
for (const origin of ['https://connect.facebook.net', 'https://www.googletagmanager.com']) {
  if (!csp.includes(origin)) failures.push(`vercel.json: CSP missing required trusted origin ${origin}`)
}
if (/script-src[^;]*unsafe-inline/.test(csp)) failures.push('vercel.json: CSP script-src must not permit unsafe-inline')
const appRule = headerRules.find(rule => rule.has?.some(condition => condition.type === 'host' && condition.value === 'app.avenize.com'))
const appHeaders = new Map((appRule?.headers ?? []).map(header => [header.key.toLowerCase(), header.value]))
if (!appHeaders.get('x-robots-tag')?.toLowerCase().includes('noindex')) failures.push('vercel.json: app host must remain noindex')
if (!appHeaders.get('cache-control')?.toLowerCase().includes('no-store')) failures.push('vercel.json: app host must remain private and non-cacheable')
const previewRule = headerRules.find(rule => rule.has?.some(condition => condition.type === 'host' && String(condition.value).includes('vercel')) && rule.headers?.some(header => header.key.toLowerCase() === 'x-robots-tag' && header.value.toLowerCase().includes('noindex')))
if (!previewRule) failures.push('vercel.json: Preview hosts must remain noindex')
const assetRule = headerRules.find(rule => rule.source === '/assets/(.*)')
if (!assetRule?.headers?.some(header => header.key.toLowerCase() === 'cache-control' && header.value.toLowerCase().includes('immutable'))) failures.push('vercel.json: hashed assets must retain immutable caching')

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
