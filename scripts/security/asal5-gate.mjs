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

// Security headers are enforced where production is actually served. Current
// production remains GitHub -> Cloudflare Worker -> avenize.com / app.avenize.com.
// Vercel Git deployments are enabled ONLY for pull-request Preview builds; the
// fail-closed ignore policy skips production, main, and builds without PR metadata.
// GitHub auto-aliasing remains disabled, so Preview cannot claim production domains.
// A Preview header check is useful, but it does not replace the production Worker check.
const workerText = fs.readFileSync('cloudflare/worker.ts', 'utf8')
if (!/Strict-Transport-Security/.test(workerText)) failures.push('cloudflare/worker.ts: HSTS missing')
if (!/Content-Security-Policy/.test(workerText)) failures.push('cloudflare/worker.ts: CSP missing')
if (/script-src[^;]*unsafe-inline/.test(workerText)) failures.push('cloudflare/worker.ts: script-src still permits unsafe-inline')
if (!/X-Content-Type-Options/.test(workerText)) failures.push('cloudflare/worker.ts: nosniff missing')
if (!/X-Frame-Options/.test(workerText)) failures.push('cloudflare/worker.ts: frame protection missing')

const vercelText = fs.readFileSync('vercel.json', 'utf8')
const vercelConfig = JSON.parse(vercelText)
if (vercelConfig.git?.deploymentEnabled !== true) failures.push('vercel.json: Git deployments must be enabled for PR Preview validation')
if (vercelConfig.github?.autoAlias !== false) failures.push('vercel.json: GitHub autoAlias must remain false so Preview cannot claim production domains')
if (vercelConfig.ignoreCommand !== 'node scripts/vercel-ignore-command.mjs') failures.push('vercel.json: Preview-only ignored build step is missing')
if (vercelConfig.buildCommand !== 'node scripts/vercel-build.mjs') failures.push('vercel.json: Vercel Preview must use the guarded browser-dependency build command')
const vercelBuild = fs.readFileSync('scripts/vercel-build.mjs', 'utf8')
if (!vercelBuild.includes("spawnSync('dnf', ['install', '-y', 'nspr', 'nss']") || !vercelBuild.includes("spawnSync('npm', ['run', 'build']")) {
  failures.push('Vercel Preview build must install Chromium runtime libraries and run the standard build')
}
if (/"headers"/.test(vercelText)) failures.push('vercel.json: must not declare headers — the current production Worker owns them')

const { shouldBuildVercelPreview } = await import('../vercel-preview-policy.mjs')
const previewPolicyCases = [
  [{ VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feature/security-fix', VERCEL_GIT_PULL_REQUEST_ID: '1079' }, true],
  [{ VERCEL_ENV: 'production', VERCEL_GIT_COMMIT_REF: 'main', VERCEL_GIT_PULL_REQUEST_ID: '' }, false],
  [{ VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'main', VERCEL_GIT_PULL_REQUEST_ID: '1079' }, false],
  [{ VERCEL_ENV: 'preview', VERCEL_GIT_COMMIT_REF: 'feature/security-fix', VERCEL_GIT_PULL_REQUEST_ID: '' }, false],
  [{}, false],
]
if (!previewPolicyCases.every(([env, expected]) => shouldBuildVercelPreview(env) === expected)) {
  failures.push('Vercel Preview policy: production, main, and missing PR metadata must fail closed')
}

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
