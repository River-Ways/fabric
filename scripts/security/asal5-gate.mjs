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

// Security headers are enforced where production is actually served. Avenize
// production is GitHub -> Cloudflare Worker -> avenize.com / app.avenize.com;
// Vercel is disabled (git.deploymentEnabled=false) and serves nothing, so a
// header block there is not an enforcement point and must not be treated as one.
// Asserting it there previously created a false requirement that both masked the
// real surface and blocked removing vercel.json's contradictory
// `Cache-Control: no-store`, which conflicted with the Worker's immutable
// caching for content-hashed assets.
const workerText = fs.readFileSync('cloudflare/worker.ts', 'utf8')
if (!/Strict-Transport-Security/.test(workerText)) failures.push('cloudflare/worker.ts: HSTS missing')
if (!/Content-Security-Policy/.test(workerText)) failures.push('cloudflare/worker.ts: CSP missing')
if (/script-src[^;]*unsafe-inline/.test(workerText)) failures.push('cloudflare/worker.ts: script-src still permits unsafe-inline')
if (!/X-Content-Type-Options/.test(workerText)) failures.push('cloudflare/worker.ts: nosniff missing')
if (!/X-Frame-Options/.test(workerText)) failures.push('cloudflare/worker.ts: frame protection missing')

const vercelText = fs.readFileSync('vercel.json', 'utf8')
if (/"deploymentEnabled"\s*:\s*true/.test(vercelText)) failures.push('vercel.json: git deployments must stay disabled')
if (/"headers"/.test(vercelText)) failures.push('vercel.json: must not declare headers — the Worker owns them')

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
