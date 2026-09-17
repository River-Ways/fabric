import { readFile } from 'node:fs/promises'

const checks = []

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}

function requireText(label, content, pattern) {
  if (!content || !pattern.test(content)) checks.push(`FAIL: ${label}`)
  else checks.push(`PASS: ${label}`)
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
requireText('Vercel Git deployments disabled', vercel, /"main":\s*false/) 
requireText('Deploy script targets Cloudflare', pkg, /"deploy":\s*"npm run deploy:cloudflare"/)

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nCloudflare production configuration: ${checks.filter((line) => line.startsWith('PASS:')).length}/${checks.length} static checks passing.`)
if (failures.length) process.exit(1)
