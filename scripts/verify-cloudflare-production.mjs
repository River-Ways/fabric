import { readFile } from 'node:fs/promises'

const checks = []

async function read(path) {
  try { return await readFile(path, 'utf8') } catch { return null }
}

function pass(label) { checks.push(`PASS: ${label}`) }
function fail(label) { checks.push(`FAIL: ${label}`) }
function note(label) { checks.push(`NOTE: ${label}`) }
// A failure caused by a Cloudflare account setting (a Managed Challenge, a
// managed robots.txt) is an external blocker. Record it so certification can
// attribute the cause instead of reporting a repository defect.
const externallyBlocked = []
function failCheck(check, label) {
  fail(label)
  if (check?.external) externallyBlocked.push(label)
}
function requireText(label, content, pattern) {
  if (!content || !pattern.test(content)) fail(label)
  else pass(label)
}

function requireAbsent(label, content, pattern) {
  if (content && pattern.test(content)) fail(label)
  else pass(label)
}

const wrangler = await read('wrangler.jsonc')
const worker = await read('cloudflare/worker.ts')
const pkg = await read('package.json')
const vercel = await read('vercel.json')
const robots = await read('public/robots.txt')
const sitemap = await read('public/sitemap.xml')

requireText('Wrangler worker name', wrangler, /"name":\s*"avenize"/)
requireText('Cloudflare worker entrypoint', wrangler, /"main":\s*"\.\/cloudflare\/worker\.ts"/)
requireText('Cloudflare static assets directory', wrangler, /"directory":\s*"\.\/dist"/)
requireText('Cloudflare SPA fallback', wrangler, /"not_found_handling":\s*"single-page-application"/)
// The Worker must see every request, including content-hashed /assets/*: the
// Worker is what sets `Cache-Control: public, max-age=31536000, immutable` for
// them. An `!/assets/*` exclusion hands those requests to the asset server,
// which serves `max-age=0, must-revalidate` -- so a repeat visitor re-downloads
// the whole JS/CSS bundle on every page load. Assert the exclusion cannot return.
requireText('Cloudflare worker-first routing covers static assets', wrangler, /"run_worker_first":\s*\[\s*"\/\*"\s*\]/)
requireAbsent('Cloudflare worker-first routing does not bypass /assets/*', wrangler, /"run_worker_first":\s*\[[^\]]*"!\/assets\/\*"/)
requireText('Apex custom domain', wrangler, /"pattern":\s*"avenize\.com"\s*,\s*"custom_domain":\s*true/)
requireText('App custom domain', wrangler, /"pattern":\s*"app\.avenize\.com"\s*,\s*"custom_domain":\s*true/)
requireText('Cloudflare asset binding', wrangler, /"binding":\s*"ASSETS"/)
requireText('Worker source exists', worker, /env\.ASSETS\.fetch/)
requireText('App host canonicalization', worker, /APP_HOST = 'app\.avenize\.com'/)
requireText('Marketing auth routing', worker, /isAppPath\(url\.pathname\)/)
requireText('Legacy host redirect', worker, /LEGACY_HOST = 'avenize\.riverwayse\.com'/)
requireText('App noindex policy', worker, /X-Robots-Tag/)
requireText('Vercel PR Preview Git deployments enabled', vercel, /"deploymentEnabled":\s*true/)
requireText('Vercel auto-alias remains disabled', vercel, /"autoAlias":\s*false/)
requireText('Vercel PR Preview ignore hook', vercel, /"ignoreCommand":\s*"node scripts\/vercel-ignore-command\.mjs"/)
requireText('Vercel Preview build command', vercel, /"buildCommand":\s*"node scripts\/vercel-build\.mjs"/)
const vercelBuildScript = await read('scripts/vercel-build.mjs')
requireText('Vercel Preview build installs Chromium runtime libraries', vercelBuildScript, /dnf.*nspr.*nss/)
requireText('Vercel Preview build runs the standard build', vercelBuildScript, /npm.*run.*build/)
const vercelPreviewPolicy = await read('scripts/vercel-preview-policy.mjs')
requireText('Vercel Preview policy requires the preview environment', vercelPreviewPolicy, /environment === 'preview'/)
requireText('Vercel Preview policy excludes main', vercelPreviewPolicy, /branch !== 'main'/)
requireText('Vercel Preview policy requires a PR id', vercelPreviewPolicy, /VERCEL_GIT_PULL_REQUEST_ID/)
requireText('Deploy script targets Cloudflare', pkg, /"deploy":\s*"npm run deploy:cloudflare"/)

// The Worker owns security headers and caching. Vercel is PR-Preview-only and must not
// carry a second, contradictory policy: its old header block declared
// `Cache-Control: no-store` on every route, which directly contradicted the
// Worker's `max-age=31536000, immutable` for content-hashed assets. Assert the
// contradiction cannot return.
requireAbsent(
  'Vercel config declares no caching policy (the Worker owns Cache-Control)',
  vercel,
  /"Cache-Control"/i
)
requireAbsent(
  'Vercel config redeclares no security headers (the Worker owns them)',
  vercel,
  /"Content-Security-Policy"|"Strict-Transport-Security"/i
)

// Vite inlines the Supabase configuration at build time. A deploy workflow that
// does not supply it publishes an app pointed at placeholder.supabase.co while
// reporting success — proven by building without the variables and watching the
// old build verifier pass. Assert both Cloudflare deploy workflows carry the
// contract, so the gate cannot be silently bypassed by editing a workflow.
const cfProduction = await read('.github/workflows/cloudflare-production.yml')
const cfPreview = await read('.github/workflows/cloudflare-preview.yml')
requireText('Production deploy supplies VITE_SUPABASE_URL', cfProduction, /VITE_SUPABASE_URL:/)
requireText('Production deploy supplies VITE_SUPABASE_ANON_KEY', cfProduction, /VITE_SUPABASE_ANON_KEY:/)
requireText('Preview deploy supplies VITE_SUPABASE_URL', cfPreview, /VITE_SUPABASE_URL:/)
requireText('Preview deploy supplies VITE_SUPABASE_ANON_KEY', cfPreview, /VITE_SUPABASE_ANON_KEY:/)
requireText('Preview deploy verifies its artifact', cfPreview, /verify:cloudflare-build/)
requireText('Production deploy verifies its artifact', cfProduction, /deploy:cloudflare/)

// Crawl surface. These files are built into dist/ and served as static assets,
// but a Cloudflare-managed robots.txt or a challenge rule can silently replace
// them in production. Assert the source is complete here and assert the SERVED
// bytes below, so an override is a failing check rather than a silent loss of
// the sitemap and the per-page allow list.
requireText('robots.txt declares the sitemap', robots, /^Sitemap:\s*https:\/\/avenize\.com\/sitemap\.xml$/m)
requireText('robots.txt keeps public pages crawlable', robots, /^Allow:\s*\/$/m)
requireText('robots.txt excludes private surfaces', robots, /^Disallow:\s*\/app$/m)
requireText('sitemap lists public pages', sitemap, /<loc>https:\/\/avenize\.com\/pricing<\/loc>/)

// One mobile application, one distribution path. The Capacitor shell in
// android/ + ios/ is the shippable mobile app: it wraps the verified web build
// and is what every store, security and signing gate targets. The retired Expo
// project under mobile/ was a second, unshippable application (no release
// channel, no store path, a duplicate design surface). A competing app tree
// must never reappear silently — if a second mobile application is ever
// intentional, it needs its own explicit release gate first.
const retiredMobile = await read('mobile/package.json')
if (retiredMobile) fail('Retired Expo app has been reinstated (mobile/package.json exists)')
else pass('Single mobile application (no competing Expo app tree)')
requireText('Shippable mobile shell is the Capacitor app', await read('capacitor.config.ts'), /appId:\s*'com\.avenize\.app'/)

// A Workers Builds commit context is only available inside the Cloudflare build
// environment. Never substitute a local sentinel: that turns a missing release
// identity into a false-green production gate.
if (process.env.WORKERS_CI_COMMIT_SHA) {
  requireText('Workers Builds commit context', process.env.WORKERS_CI_COMMIT_SHA, /^[0-9a-f]{7,64}$/i)
} else {
  note('Workers Builds commit context is unavailable outside the Cloudflare build environment')
}

let browserSession = null

async function browserProbe(url, includeBody = false) {
  if (!browserSession) {
    const { chromium } = await import('@playwright/test')
    const browser = await chromium.launch({ headless: true })
    const context = await browser.newContext()
    const page = await context.newPage()
    page.setDefaultNavigationTimeout(45_000)
    browserSession = { browser, context, page }
  }

  const expected = new URL(url)
  const responses = []
  const onResponse = (response) => {
    try {
      const actual = new URL(response.url())
      if (actual.origin === expected.origin && actual.pathname === expected.pathname) responses.push(response)
    } catch {
      // Ignore non-HTTP responses.
    }
  }

  const { page } = browserSession
  page.on('response', onResponse)
  try {
    await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 45_000 })
  } catch {
    // Cloudflare may return the challenge response before its JS completes.
  }
  // Allow the normal browser challenge script to run and, if successful,
  // navigate back to the requested resource. No challenge bypass is used.
  await page.waitForTimeout(8_000)
  page.off('response', onResponse)

  const response = responses.at(-1)
  if (!response) return null
  return {
    status: response.status(),
    headers: await response.allHeaders(),
    body: includeBody ? await response.text().catch(() => '') : '',
  }
}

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
      // The OCR runtime is served from the application's own origin, not a
      // separate asset host: Receipts.tsx loads `/tesseract/worker.min.js` and
      // the Worker lists `/tesseract/` in STATIC_ASSET_PREFIXES. `assets.`
      // is not a configured route in wrangler.jsonc, so asserting it would
      // fail on a correct deployment. Assert the path the app actually uses.
      label: 'Vendored Tesseract OCR worker is served same-origin',
      url: 'https://app.avenize.com/tesseract/worker.min.js',
      status: 200,
      headers: { 'content-type': /javascript/ },
    },
    {
      label: 'Public sitemap is reachable',
      url: 'https://avenize.com/sitemap.xml',
      status: 200,
      headers: {},
      external: true,
    },
    {
      label: 'Served robots.txt is the repository file',
      url: 'https://avenize.com/robots.txt',
      status: 200,
      headers: {},
      // The repository file excludes private surfaces. A Cloudflare-managed
      // robots.txt does not, and it also drops the Sitemap directive.
      bodyIncludes: 'Disallow: /app',
      external: true,
    },
  ]

  for (const check of liveChecks) {
    try {
      const response = await fetch(check.url, { redirect: 'manual' })
      let status = response.status
      let headers = Object.fromEntries(response.headers.entries())
      let body = check.bodyIncludes ? await response.text() : ''

      // A normal fetch cannot execute Cloudflare's Managed Challenge. Retry
      // only challenged responses in a real JS-capable browser, preserving
      // Bot Fight Mode rather than weakening or bypassing the protection.
      if (status === 403 || headers['cf-mitigated'] === 'challenge') {
        try {
          const browserResult = await browserProbe(check.url, Boolean(check.bodyIncludes))
          if (browserResult) {
            status = browserResult.status
            headers = browserResult.headers
            body = browserResult.body
          }
        } catch (browserError) {
          headers['x-avenize-browser-probe-error'] = browserError instanceof Error ? browserError.message : 'browser probe failed'
        }
      }

      if (status !== check.status) {
        const mitigation = headers['cf-mitigated']
        const ray = headers['cf-ray']
        const browserError = headers['x-avenize-browser-probe-error']
        const suffix = [
          mitigation ? `cf-mitigated=${mitigation}` : '',
          ray ? `cf-ray=${ray}` : '',
          browserError ? `browser-fallback=${browserError}` : '',
        ].filter(Boolean).join(', ')
        failCheck(check, `${check.label} (got HTTP ${status}${suffix ? `; ${suffix}` : ''})`)
        continue
      }
      let ok = true
      for (const [header, expected] of Object.entries(check.headers)) {
        const actual = headers[header.toLowerCase()]
        if (!actual || !expected.test(actual)) ok = false
      }
      if (ok && check.bodyIncludes && !body.includes(check.bodyIncludes)) ok = false
      if (ok) pass(check.label)
      else if (check.bodyIncludes) failCheck(check, `${check.label} (served content does not match the repository file)`)
      else failCheck(check, `${check.label} (required response headers missing or incorrect)`)
    } catch (error) {
      failCheck(check, `${check.label} (${error instanceof Error ? error.message : 'request failed'})`)
    }
  }
  if (browserSession) await browserSession.browser.close().catch(() => {})
}

const failures = checks.filter((line) => line.startsWith('FAIL:'))
const passes = checks.filter((line) => line.startsWith('PASS:'))
const notes = checks.filter((line) => line.startsWith('NOTE:'))
const externalBlocker = failures.some(line => line.includes('cf-mitigated=challenge')) || externallyBlocked.length > 0
console.log(checks.join('\n'))
console.log(`\nCloudflare production configuration: ${passes.length}/${checks.length - notes.length} checks passing; ${notes.length} non-blocking note(s).`)
if (process.env.VERIFY_CLOUDFLARE_LIVE === '1' && externalBlocker) {
  console.log('LIVE BLOCKER: Cloudflare challenge shielded at least one production probe. This requires a Cloudflare-side verifier allowlist/bypass or an operator browser verification; the application cannot safely override this from source code.')
}
if (process.env.VERIFY_CLOUDFLARE_LIVE === '1' && externallyBlocked.length) {
  console.log(`LIVE BLOCKER (Cloudflare account settings, not repository defects):\n  ${externallyBlocked.join('\n  ')}`)
}
// Keep certification fail-closed, but distinguish an external delivery blocker
// from a repository/configuration failure. Continuous execution can safely
// continue autonomous work when the blocker is outside the application,
// while launch certification still remains NO-GO until the blocker clears.
if (failures.length) process.exit(externalBlocker ? 2 : 1)
