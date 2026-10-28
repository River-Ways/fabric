import { readFile } from 'node:fs/promises'
import { execFileSync } from 'node:child_process'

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
requireText('Vercel Git deployments disabled', vercel, /"deploymentEnabled":\s*false/)
requireText('Vercel ignore hook is fail-closed', vercel, /"ignoreCommand":\s*"node scripts\/vercel-ignore-command\.mjs"/)
requireText('Deploy script targets Cloudflare', pkg, /"deploy":\s*"npm run deploy:cloudflare"/)

// The Worker owns security headers and caching. Vercel is disabled and must not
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

// ---------------------------------------------------------------------------
// Deployed-commit identity (gap R4).
//
// WHY: every live check above asserts a STATUS CODE or a HEADER. None can tell
// "production is running the commit we promoted" from "production is running
// something else and the site still answers 200". A promotion that ships a
// stale build, and a rollback that reports success but re-points at the wrong
// version, both pass every existing check — so recovery proceeds on a false
// belief that the right code is live.
//
// HOW, AND WHY NOT THE OBVIOUS WAY: comparing the content-hashed bundle NAME
// against a local build does NOT work here. The bundle embeds VITE_GIT_SHA
// (BetaFeedbackButton renders it as "App version"), so the SAME source produces
// different bytes — and therefore a different hash — for every commit. Measured:
// building one unchanged tree with two different VITE_GIT_SHA values produced
// `index-UbsF6iFk.js` and `index-BCzHtqUd.js`. A hash comparison would report a
// mismatch on every correct deploy.
//
// So compare the IDENTITY the bundle carries, not its bytes: read the commit
// SHA out of the live bundle and compare it with the commit under test. That is
// invariant to build-environment differences and answers the question that
// actually matters — is production running THIS commit?
//
// A mismatch is a NOTE, not a FAILURE. After a deliberate rollback the live
// commit SHOULD differ from the tree — failing there would punish correct
// recovery. The defect being closed is an UNDETECTED mismatch.
// ---------------------------------------------------------------------------
async function checkDeployedCommitIdentity() {
  const label = 'Deployed commit identity (R4)'

  // Expected commit: explicit override, else the checked-out tree.
  let expected = process.env.EXPECTED_DEPLOY_SHA || process.env.GITHUB_SHA || null
  if (!expected) {
    try {
      expected = execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim()
    } catch {
      expected = null
    }
  }

  try {
    // Follow the redirect: the app host 307s / to the shell, and the document
    // referencing the entry chunk is only in the final response.
    const shell = await fetch('https://app.avenize.com/', { redirect: 'follow' })
    const html = await shell.text()
    const entryMatch = /assets\/(index-[A-Za-z0-9_-]+\.js)/.exec(html)
    if (!entryMatch) {
      note(`${label} — live HTML carried no entry chunk (HTTP ${shell.status}); identity not confirmable from this probe`)
      return
    }
    const entryUrl = `https://app.avenize.com/assets/${entryMatch[1]}`

    const bundleResponse = await fetch(entryUrl)
    const bundle = await bundleResponse.text()

    // The bundle carries the SHA as the string literal rendered next to
    // "App version: ". Anchor on that literal so an unrelated hash elsewhere in
    // the bundle cannot be mistaken for the commit.
    const anchor = bundle.indexOf('App version:')
    const liveSha = anchor < 0
      ? null
      : /[0-9a-f]{7,40}/.exec(bundle.slice(anchor, anchor + 80))?.[0] ?? null

    if (!liveSha) {
      note(`${label} — the served bundle carries no commit SHA (built without VITE_GIT_SHA); identity not confirmable`)
      return
    }
    if (!expected) {
      note(`${label} — live bundle is commit ${liveSha}; no expected commit available to compare against`)
      return
    }

    const shortLive = liveSha.slice(0, 7)
    const shortExpected = expected.slice(0, 7)
    if (liveSha === expected || shortLive === shortExpected) {
      pass(`${label} — production is running ${shortLive}`)
    } else {
      note(`${label} — production serves ${shortLive}, this tree is ${shortExpected} (expected after a deliberate rollback or if production lags; otherwise the promotion published a different commit)`)
    }
  } catch (error) {
    note(`${label} — could not read the live bundle (${error instanceof Error ? error.message : 'request failed'})`)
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
      if (response.status !== check.status) {
        const mitigation = response.headers.get('cf-mitigated')
        const ray = response.headers.get('cf-ray')
        const suffix = [mitigation ? `cf-mitigated=${mitigation}` : '', ray ? `cf-ray=${ray}` : ''].filter(Boolean).join(', ')
        failCheck(check, `${check.label} (got HTTP ${response.status}${suffix ? `; ${suffix}` : ''})`)
        continue
      }
      let ok = true
      for (const [header, expected] of Object.entries(check.headers)) {
        const actual = response.headers.get(header)
        if (!actual || !expected.test(actual)) ok = false
      }
      if (ok && check.bodyIncludes) {
        const body = await response.text()
        if (!body.includes(check.bodyIncludes)) ok = false
      }
      if (ok) pass(check.label)
      else if (check.bodyIncludes) failCheck(check, `${check.label} (served content does not match the repository file)`)
      else failCheck(check, `${check.label} (required response headers missing or incorrect)`)
    } catch (error) {
      failCheck(check, `${check.label} (${error instanceof Error ? error.message : 'request failed'})`)
    }
  }

  await checkDeployedCommitIdentity()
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
