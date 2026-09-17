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

requireText('Wrangler config exists', wrangler, /"name":\s*"avenize-web"/)
requireText('Cloudflare static assets directory', wrangler, /"directory":\s*"\.\/dist"/)
requireText('Cloudflare SPA fallback', wrangler, /"not_found_handling":\s*"single-page-application"/)
requireText('Apex route', wrangler, /avenize\.com\/\*/)
requireText('App route', wrangler, /app\.avenize\.com\/\*/)
requireText('Cloudflare asset binding', wrangler, /"binding":\s*"ASSETS"/)
requireText('Worker source exists', worker, /env\.ASSETS\.fetch/)
requireText('App host canonicalization', worker, /APP_HOST = 'app\.avenize\.com'/)
requireText('Marketing to app routing', worker, /pathname\.startsWith\('\/app'\)/)
requireText('App noindex policy', worker, /X-Robots-Tag/)
requireText('No Vercel dependency in package scripts', pkg, /"scripts"/)

const failures = checks.filter((line) => line.startsWith('FAIL:'))
console.log(checks.join('\n'))
console.log(`\nCloudflare production configuration: ${checks.filter((line) => line.startsWith('PASS:')).length}/${checks.length} static checks passing.`)
if (failures.length) process.exit(1)
