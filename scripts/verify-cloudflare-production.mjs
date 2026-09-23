import { readFile } from 'node:fs/promises'

const checks = []

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}

function pass(label) { checks.push(`PASS: ${label}`) }
function fail(label) { checks.push(`FAIL: ${label}`) }
// A note records an observation that is neither a pass nor a failure. It exists
// so an unverifiable-from-the-repo condition cannot be laundered into a PASS.
function note(label) { checks.push(`NOTE: ${label}`) }
function requireText(label, content, pattern) {
  if (!content || !pattern.test(content)) fail(label)
  else pass(label)
}

const wrangler = await read('wrangler.jsonc')
const worker = await read('cloudflare/worker.ts')
const pkg = await read('package.json')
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
requireText('Vercel Git deployments disabled', vercel, /"deploymentEnabled":\s*false/)
requireText('Vercel ignore hook is fail-closed', vercel, /"ignoreCommand":\s*"node scripts\/vercel-ignore-command\.mjs"/)
requireText('Deploy script targets Cloudflare', pkg, /"deploy":\s*"npm run deploy:cloudflare"/)
// Workers Builds commit context.
//
// This previously read:
//     requireText('Workers Builds commit context',
//                 process.env.WORKERS_CI_COMMIT_SHA || 'local', /.+/)
// which PASSED with the variable unset — `'local'` matches /.+/ — so it was
// vacuous and could never fail. It was then cited as "direct evidence" that
// Workers Builds deploys production. That inference was circular: the only
// thing the assertion proved was that the assertion existed.
//
// There is no Workers Builds configuration in this repository (wrangler.jsonc
// has no `build` section, and `cloudflare-production.yml` has never existed on
// any branch), and docs/operations/CLOUDFLARE_PRODUCTION.md states the opposite
// of the earlier claim: "Cloudflare Workers Builds is NOT the current
// production trigger."
//
// A repo-side assertion cannot prove a platform-side deploy exists. So this
// check now reports an OBSERVATION instead of asserting a deploy mechanism, and
// it never claims PASS on an empty variable.
const workersCiSha = process.env.WORKERS_CI_COMMIT_SHA || '';
if (workersCiSha) {
  pass(`Workers Builds commit context (${workersCiSha.slice(0, 12)} — a Workers Builds run)`)
} else {
  note('Workers Builds commit context: ABSENT — this is not a Workers Builds run, so this process cannot witness the production deploy mechanism. The deploy path is stated in docs/operations/CLOUDFLARE_PRODUCTION.md and is not provable from repository contents.')
}
// The revision marker is what lets deployment be tied to a commit. Assert the
// plumbing exists in the build so it cannot be silently dropped.
requireText('Build bakes a revision marker', pkg, /build-revision\.mjs/)
requireText('Deployment revision checker exists', await read('scripts/verify-deployment-revision.mjs'), /MATCH:/)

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
const passes = checks.filter((line) => line.startsWith('PASS:'))
const notes = checks.filter((line) => line.startsWith('NOTE:'))
console.log(checks.join('\n'))
// Report the three classes separately. Folding notes into the numerator would
// let an unverifiable condition read as a pass, which is the defect this
// script's Workers Builds check was fixed for.
console.log(
  `\nCloudflare production configuration: ${passes.length} passing, ` +
  `${failures.length} failing, ${notes.length} unverifiable-from-repo.`,
)
if (failures.length) process.exit(1)
