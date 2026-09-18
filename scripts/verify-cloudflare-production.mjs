import { readFile } from 'node:fs/promises'

const checks = []

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}

function pass(label) { checks.push(`PASS: ${label}`) }
function fail(label) { checks.push(`FAIL: ${label}`) }
function requireText(label, content, pattern) {
  if (!content || !pattern.test(content)) fail(label)
  else pass(label)
}

const wrangler = await read('wrangler.jsonc')
const worker = await read('cloudflare/worker.ts')
const pkg = await read('package.json')
const workflow = await read('.github/workflows/cloudflare-production.yml')
const vercel = await read('vercel.json')

requireText('Wrangler worker name', wrangler, /"name":\s*"avenize"/)
requireText('Cloudflare worker entrypoint', wrangler, /"main":\s*"\.\/cloudflare\/worker\.ts"/)
requireText('Cloudflare static assets directory', wrangler, /"directory":\s*"\.\/dist"/)
requireText('Cloudflare SPA fallback', wrangler, /"not_found_handling":\s*"single-page-application"/)
requireText('Cloudflare worker-first SPA routing', wrangler, /"run_worker_first":\s*\[\s*"\/\*",\s*"!\/assets\/\*"\s*\]/)
requireText('Apex custom domain', wrangler, /"pattern":\s*"avenize\.com"\s*,\s*"custom_domain":\s*true/)
requireText('App custom domain', wrangler, /"pattern":\s*"app\.avenize\.com"\s*,\s*"custom_domain":\s*true/)
requireText('Cloudflare asset binding', wrangler, /"binding":\s*"ASSETS"/)
requireText('Worker source exists', worker, /env\.ASSETS\.fetch/)
requireText('App host canonicalization', worker, /APP_HOST = 'app\.avenize\.com'/)
requireText('Marketing auth routing', worker, /isAppPath\(url\.pathname\)/)
requireText('Legacy host redirect', worker, /LEGACY_HOST = 'avenize\.riverwayse\.com'/)
requireText('App noindex policy', worker, /X-Robots-Tag/)
requireText('Cloudflare production workflow is manual', workflow, /workflow_dispatch:/)
requireText('Cloudflare production promotion is main-only', workflow, /github\.ref == 'refs\/heads\/main'/)
requireText('Cloudflare deployment is pinned', workflow, /wrangler@4\.133\.0 deploy/)
requireText('Vercel Git deployments disabled', vercel, /"deploymentEnabled":\s*false/)
requireText('Vercel ignore hook is fail-closed', vercel, /"ignoreCommand":\s*"node scripts\/vercel-ignore-command\.mjs"/)
requireText('Deploy script targets Cloudflare', pkg, /"deploy":\s*"npm run deploy:cloudflare"/)

if (process.env.VERIFY_CLOUDFLARE_LIVE === '1') {
  const liveChecks = [
    {
      label: 'Marketing home returns 200',
      url: 'https://avenize.com/',
      status: 200,
      headers: {},
    },
    {
      label: 'App root redirects to /app',
      url: 'https://app.avenize.com/',
      status: 307,
      headers: { location: /\/app(?:\?|$)/ },
    },
    {
      label: 'App login is reachable',
      url: 'https://app.avenize.com/login',
      status: 200,
      headers: { 'x-robots-tag': /noindex/i },
    },
    {
      label: 'Marketing signup redirects to app host',
      url: 'https://avenize.com/signup',
      status: 308,
      headers: { location: /^https:\/\/app\.avenize\.com\/signup(?:\?|$)/i },
    },
    {
      label: 'R2 Tesseract worker is reachable',
      url: 'https://assets.avenize.com/tesseract/worker.min.js',
      status: 200,
      headers: { 'access-control-allow-origin': /.+/ },
    },
  ]

  for (const check of liveChecks) {
    try {
      const response = await fetch(check.url, { redirect: 'manual' })
      if (response.status !== check.status) {
        fail(`${check.label} (got HTTP ${response.status})`)
        continue
      }
      let ok = true
      for (const [header, expected] of Object.entries(check.headers)) {
        const actual = response.headers.get(header)
        if (!actual || !expected.test(actual)) ok = false
      }
      if (ok) pass(check.label)
      else fail(`${check.label} (required response headers missing or incorrect)`)
    } catch (error) {
      fail(`${check.label} (${error instanceof Error ? error.message : 'request failed'})`)
    }
  }
}

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nCloudflare production configuration: ${checks.filter((line) => line.startsWith('PASS:')).length}/${checks.length} checks passing.`)
if (failures.length) process.exit(1)
