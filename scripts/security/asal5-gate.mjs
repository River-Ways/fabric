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

// Cloudflare Worker is still the live production enforcement point. Vercel is
// the intended target platform, but automatic Git deployments remain disabled
// until a controlled Preview candidate passes independent validation and the
// user approves cutover. This gate checks the current live surface; candidate
// headers are checked separately before promotion. The former global
// `Cache-Control: no-store` rule conflicted with immutable hashed assets.
const vercelConfig = JSON.parse(fs.readFileSync('vercel.json', 'utf8'))
const vercelAppRewrite = vercelConfig.rewrites?.some((rule) =>
  rule.source === '/(.*)' && rule.destination === '/index.html' &&
  rule.has?.some((condition) => condition.type === 'host' && condition.value === 'app.avenize.com')
)
const vercelSignupRewrite = vercelConfig.rewrites?.some((rule) => rule.source === '/signup' && rule.destination === '/index.html')
const vercelSignupRedirect = vercelConfig.redirects?.some((rule) =>
  rule.source === '/signup' && rule.destination === 'https://app.avenize.com/signup' &&
  rule.has?.some((condition) => condition.type === 'host' && condition.value === 'avenize.com')
)
if (!vercelAppRewrite || !vercelSignupRewrite || !vercelSignupRedirect) failures.push('vercel.json: host-aware app routing and signup fallback missing')
const vercelHeaderRule = vercelConfig.headers?.find((rule) => rule.source === '/(.*)')
const vercelHeaders = Object.fromEntries((vercelHeaderRule?.headers ?? []).map((header) => [header.key.toLowerCase(), header.value]))
if (vercelHeaders['x-frame-options'] !== 'DENY') failures.push('vercel.json: candidate frame protection missing')
if (vercelHeaders['x-content-type-options'] !== 'nosniff') failures.push('vercel.json: candidate nosniff missing')
if (!/frame-ancestors 'none'/.test(vercelHeaders['content-security-policy'] ?? '')) failures.push('vercel.json: candidate CSP frame protection missing')
if (!/max-age=63072000/.test(vercelHeaders['strict-transport-security'] ?? '')) failures.push('vercel.json: candidate HSTS missing')

const workerText = fs.readFileSync('cloudflare/worker.ts', 'utf8')
if (!/Strict-Transport-Security/.test(workerText)) failures.push('cloudflare/worker.ts: HSTS missing')
if (!/Content-Security-Policy/.test(workerText)) failures.push('cloudflare/worker.ts: CSP missing')
if (/script-src[^;]*unsafe-inline/.test(workerText)) failures.push('cloudflare/worker.ts: script-src still permits unsafe-inline')
if (!/X-Content-Type-Options/.test(workerText)) failures.push('cloudflare/worker.ts: nosniff missing')
if (!/X-Frame-Options/.test(workerText)) failures.push('cloudflare/worker.ts: frame protection missing')

const vercelText = fs.readFileSync('vercel.json', 'utf8')
if (/"deploymentEnabled"\s*:\s*true/.test(vercelText)) failures.push('vercel.json: git deployments must stay disabled')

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
