#!/usr/bin/env node
/**
 * Verify the artifact Cloudflare is about to serve.
 *
 * This runs inside `npm run deploy:cloudflare`, between the build and the
 * `wrangler deploy`, so a bad artifact fails the deploy instead of reaching
 * production.
 *
 * It previously asserted only that dist/index.html existed. That is not enough:
 * a build with no VITE_SUPABASE_URL still produces an index.html and a full
 * bundle, and the deploy would publish an app that connects to
 * placeholder.supabase.co while the release reported success. The check now
 * covers the bundle configuration and the static pages the Worker routes to.
 */
import { access, readFile, stat } from 'node:fs/promises'
import { inspectBundle, bundleProblems, PLACEHOLDER } from './lib/bundle-env.mjs'

const failures = []
const passes = []
const pixelId = (process.env.VITE_META_PIXEL_ID ?? '').trim()
if (!/^\d{6,20}$/.test(pixelId)) fail('VITE_META_PIXEL_ID is missing or malformed in the Cloudflare fallback build environment')

function fail(message) {
  failures.push(message)
}

async function requireFile(artifact) {
  try {
    await access(artifact)
    const info = await stat(artifact)
    if (!info.isFile() || info.size === 0) throw new Error('file is missing or empty')
    passes.push(`${artifact} exists and is non-empty`)
  } catch (error) {
    fail(`${artifact} is not a valid production build (${error instanceof Error ? error.message : 'unknown error'})`)
  }
}

// --- 1. The entry document ------------------------------------------------
await requireFile('dist/index.html')

// --- 2. The Worker's marketing routes -------------------------------------
// cloudflare/worker.ts serves these from env.ASSETS by rewriting the path to
// `<page>/index.html`. If a page is missing from dist the route silently falls
// through to the SPA shell, so a public marketing URL starts returning the
// application instead of the page. Assert the built files the Worker depends on.
const STATIC_MARKETING_PAGES = [
  'dist/marketing/index.html',
  'dist/pricing/index.html',
  'dist/security/index.html',
  'dist/answers/index.html',
  'dist/answers/who-is-avenize-for/index.html',
  'dist/alternatives/index.html',
  'dist/alternatives/asana/index.html',
  'dist/alternatives/clickup/index.html',
  'dist/alternatives/hubspot/index.html',
  'dist/alternatives/monday/index.html',
  'dist/alternatives/odoo/index.html',
  'dist/alternatives/salesforce/index.html',
  'dist/alternatives/zoho/index.html',
  'dist/compare/avenize-vs-asana/index.html',
  'dist/compare/avenize-vs-clickup/index.html',
  'dist/compare/avenize-vs-hubspot/index.html',
  'dist/compare/avenize-vs-monday/index.html',
  'dist/compare/avenize-vs-odoo/index.html',
  'dist/compare/avenize-vs-salesforce/index.html',
  'dist/compare/avenize-vs-zoho/index.html',
  'dist/answers/avenize-security/index.html',
  'dist/answers/avenize-vs-crm/index.html',
  'dist/answers/business-operating-system/index.html',
  'dist/answers/multi-subsidiary/index.html',
  'dist/answers/replace-multiple-business-apps/index.html',
  'dist/answers/what-is-avenize/index.html',
  'dist/compare/index.html',
  'dist/features/crm/index.html',
  'dist/features/finance/index.html',
  'dist/features/inventory/index.html',
  'dist/features/accounting/index.html',
  'dist/features/people/index.html',
  'dist/features/projects/index.html',
  'dist/features/tasks/index.html',
  'dist/features/automations/index.html',
  'dist/resources/business-operating-system/index.html',
  'dist/resources/odoo-alternative-african-smes/index.html',
]
for (const page of STATIC_MARKETING_PAGES) await requireFile(page)

const STATIC_CONSENT_PAGES = [
  'dist/marketing/index.html',
  'dist/pricing/index.html',
  'dist/download/index.html',
  'dist/delete-account.html',
]
for (const file of ['dist/marketing-consent.js', 'dist/marketing-consent.css', 'dist/marketing-home.js', 'dist/download.js', 'dist/download.css', 'dist/delete-account.css']) await requireFile(file)
for (const page of STATIC_CONSENT_PAGES) {
  try {
    const html = await readFile(page, 'utf8')
    const routeAssetsMissing =
      (page === 'dist/marketing/index.html' && !html.includes('/marketing-home.js')) ||
      (page === 'dist/download/index.html' && (!html.includes('/download.js') || !html.includes('/download.css'))) ||
      (page === 'dist/delete-account.html' && !html.includes('/delete-account.css'))
    if (!html.includes('name="meta-pixel-id"') || !html.includes(pixelId) || !html.includes('/marketing-consent.js') || !html.includes('/marketing-consent.css') || routeAssetsMissing) fail(page + ' is missing consent controls, route assets or configured Pixel ID')
    if (/<script\b(?![^>]*\bsrc=)[^>]*>/i.test(html) || /<style\b/i.test(html)) fail(page + ' contains inline script/style blocked by the production CSP')
  } catch (error) {
    fail(`${page} could not be validated (${error instanceof Error ? error.message : 'unknown error'})`)
  }
}
passes.push('static public routes ship consent controls, Pixel metadata and CSP-compatible markup')

// --- 3. The OCR runtime ---------------------------------------------------
// Receipt OCR (src/pages/Receipts.tsx) loads tesseract from the app origin
// (`/tesseract/...`), deliberately vendored so there is no CDN fetch at
// runtime. If these stop shipping, the feature breaks silently in production
// rather than failing loudly, so assert them with the rest of the artifact.
const OCR_ASSETS = [
  'dist/tesseract/worker.min.js',
  'dist/tesseract/tesseract-core-lstm.wasm.js',
  'dist/tesseract/tesseract-core-lstm.wasm',
  'dist/tesseract/lang/eng.traineddata.gz',
]
for (const asset of OCR_ASSETS) await requireFile(asset)

// --- 4. Social preview metadata -------------------------------------------
// These pages are hand-authored, so a page can ship with a correct title and
// canonical URL yet no social preview at all — which is what had happened to
// pricing, security, every features/* page and both resources/* pages. Sharing
// any of them produced a bare link.
for (const page of STATIC_MARKETING_PAGES) {
  const html = await readFile(page, 'utf8')
  const canonical = (html.match(/<link[^>]+rel=["']canonical["'][^>]*href=["']([^"']+)["']/i) || [])[1]
  const ogUrl = (html.match(/<meta[^>]+property=["']og:url["'][^>]*content=["']([^"']+)["']/i) || [])[1]
  const ogTitle = /<meta[^>]+property=["']og:title["'][^>]*content=["'][^"']+["']/i.test(html)
  const twitterCard = /<meta[^>]+name=["']twitter:card["'][^>]*content=["'][^"']+["']/i.test(html)

  if (!ogTitle) fail(`${page} has no og:title (no social preview)`)
  if (!twitterCard) fail(`${page} has no twitter:card (no preview on X)`)
  // og:url must agree with the canonical, or a share can point at another page.
  if (canonical && ogUrl && canonical !== ogUrl) {
    fail(`${page} og:url (${ogUrl}) does not match its canonical (${canonical})`)
  }
}

// Every static public route must ship with the same navigable shell. The main
// marketing homepage has its own separately maintained contract.
for (const page of STATIC_MARKETING_PAGES) {
  if (page === 'dist/marketing/index.html') continue
  const html = await readFile(page, 'utf8')
  if (!/<html[^>]*\blang=/i.test(html)) fail(`${page} has no explicit document language`)
  if (!/<meta[^>]+name=["']viewport["']/i.test(html)) fail(`${page} has no responsive viewport`)
  if (!/<link[^>]+href=["']\/discovery\.css["']/i.test(html)) fail(`${page} does not load the shared design stylesheet`)
  if (!/<header class="nav site-header">/.test(html)) fail(`${page} has no canonical site navigation`)
  if (!/<footer class="site-footer">/.test(html)) fail(`${page} has no canonical site footer`)
}
passes.push('all static marketing routes use canonical navigation/footer, responsive viewport, document language and shared stylesheet')

passes.push('every marketing page carries a social preview')

// --- 4b. Inclusive audience answer contract --------------------------------
const audienceAnswer = 'dist/answers/who-is-avenize-for/index.html'
try {
  const html = await readFile(audienceAnswer, 'utf8')
  for (const token of ['Who is Avenize for?', 'Is Avenize only for business owners?', 'employees', 'invited team member', 'FAQPage']) {
    if (!html.includes(token)) fail(`${audienceAnswer} is missing required audience/AEO content: ${token}`)
  }
  const canonical = (html.match(/<link[^>]+rel=["']canonical["'][^>]*href=["']([^"']+)["']/i) || [])[1]
  if (canonical !== 'https://avenize.com/answers/who-is-avenize-for') fail(`${audienceAnswer} has an incorrect canonical URL`)
  passes.push('inclusive audience answer content and canonical are present')
} catch (error) {
  fail(`${audienceAnswer} could not be validated (${error instanceof Error ? error.message : 'unknown error'})`)
}

// --- 5. The crawl surface -------------------------------------------------
// A Cloudflare-managed robots.txt can replace the served file, but the built
// one must at least be correct — otherwise every deployment ships the wrong
// crawl policy.
await requireFile('dist/robots.txt')
await requireFile('dist/sitemap.xml')

// --- 6. The application can actually reach Supabase ------------------------
// This is the check that was missing. Without it, the release path publishes a
// dead artifact and reports success.
const bundle = inspectBundle('dist/assets')
if (!bundle.ok) {
  fail(`cannot inspect the built bundle (${bundle.reason})`)
} else {
  const problems = bundleProblems(bundle)
  if (problems.length === 0) {
    passes.push(
      `bundle carries a real Supabase configuration (${bundle.projectUrls.join(', ')}, publishable key present)`
    )
  } else {
    for (const problem of problems) fail(problem)
  }
  if (pixelId && !await Promise.any(bundle.files.map(async (file) => (await readFile(file, 'utf8')).includes(pixelId) ? true : Promise.reject(new Error('not found')))).catch(() => false)) fail('built JavaScript does not contain the configured Meta Pixel ID')
  if (bundle.placeholderRefs > 0) {
    fail(
      `bundle references the ${PLACEHOLDER} fallback ${bundle.placeholderRefs} time(s) — ` +
        `VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY were not supplied to the build`
    )
  }
}

// --- Report ---------------------------------------------------------------
for (const line of passes) console.log(`PASS: ${line}`)
if (failures.length > 0) {
  console.error('')
  for (const line of failures) console.error(`FAIL: ${line}`)
  console.error('\nThe artifact is not deployable. Fix the build inputs above and re-run.')
  console.error('Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY for the build step.')
  process.exit(1)
}

console.log(
  `\nCloudflare deployment artifact check passed (${passes.length} checks: entry document, ` +
    `${STATIC_MARKETING_PAGES.length} marketing routes, ${OCR_ASSETS.length} OCR runtime assets, ` +
    `crawl surface, social preview, bundle configuration).`
)
