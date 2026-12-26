export interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> }
  // Set only as a Cloudflare Worker secret; never commit the value.
  HEALTHCHECK_TOKEN?: string
}

const APP_HOST = 'app.avenize.com'
const MARKETING_HOSTS = new Set(['avenize.com', 'www.avenize.com'])
const APP_PATHS = new Set([
  '/app', '/login', '/signup', '/forgot-password', '/update-password',
  '/onboarding', '/auth/callback',
])
const STATIC_MARKETING_PREFIXES = ['/answers/', '/alternatives/', '/compare/']
// Public SPA routes the application itself owns on the marketing host (booking,
// lead capture, legal, industry landing pages, knowledge). An unknown path that
// is neither a static marketing page nor one of these must be a real 404 rather
// than a 200 SPA-shell soft-404 — the single-page-app asset fallback would
// otherwise serve index.html with `index, follow` for any misspelled URL.
const SPA_PUBLIC_PAGES = new Set([
  '/book', '/leads', '/lead', '/growth', '/resources', '/knowledge',
  '/contact', '/privacy', '/terms', '/cookies', '/download',
])
// Token-bearing links (signing, invitations, quotes, client portal) are built
// from the caller's origin and the configured APP_URL, so they must resolve on
// the marketing host too — a customer link can never be turned into a 404.
const SPA_PUBLIC_PREFIXES = [
  '/book/', '/lead/', '/industry/', '/resources/', '/knowledge/',
  '/sign/', '/join/', '/portal/', '/quote/',
]
const STATIC_MARKETING_PAGES = new Set([
  '/', '/pricing', '/security',
  '/features/crm', '/features/finance', '/features/inventory',
  '/features/accounting', '/features/people', '/features/projects',
  '/features/tasks', '/features/automations',
  '/answers', '/alternatives', '/compare',
  '/alternatives/zoho', '/alternatives/hubspot', '/alternatives/odoo',
  '/alternatives/monday', '/alternatives/clickup', '/alternatives/asana',
  '/alternatives/salesforce',
  '/answers/what-is-avenize', '/answers/who-is-avenize-for', '/answers/business-operating-system',
  '/answers/avenize-security', '/answers/avenize-vs-crm',
  '/answers/multi-subsidiary', '/answers/replace-multiple-business-apps',
  '/compare/avenize-vs-zoho', '/compare/avenize-vs-hubspot',
  '/compare/avenize-vs-odoo', '/compare/avenize-vs-monday',
  '/compare/avenize-vs-clickup', '/compare/avenize-vs-asana',
  '/compare/avenize-vs-salesforce',
  '/resources/business-operating-system', '/resources/odoo-alternative-african-smes',
])

function redirect(url: URL, destination: string, status = 308): Response {
  const target = new URL(destination)
  target.search = url.search
  return Response.redirect(target.toString(), status)
}

function isAppPath(pathname: string): boolean {
  return [...APP_PATHS].some((path) => pathname === path || pathname.startsWith(`${path}/`))
}

// A path the marketing host is allowed to hand to the SPA shell. Anything else
// on the marketing host is a misspelling and must be a real 404.
function isKnownSpaRoute(pathname: string): boolean {
  if (SPA_PUBLIC_PAGES.has(pathname)) return true
  return SPA_PUBLIC_PREFIXES.some((prefix) => pathname.startsWith(prefix))
}

// Real build artifacts (assets, fonts, icons, brand images, the vendored OCR
// runtime) and any request for a file with an extension must always be served
// by the asset binding, never converted into a 404 by the marketing-host guard.
const STATIC_ASSET_PREFIXES = ['/assets/', '/fonts/', '/icons/', '/brand/', '/tesseract/']
function isStaticAssetPath(pathname: string): boolean {
  if (STATIC_ASSET_PREFIXES.some((prefix) => pathname.startsWith(prefix))) return true
  const last = pathname.slice(pathname.lastIndexOf('/') + 1)
  return last.includes('.')
}

// Request the SPA shell explicitly. Cloudflare's implicit asset fallback is
// disabled (html_handling: "none" in wrangler.jsonc) because it canonicalised
// the explicit /index.html marketing fetches into 307 redirects — which looped
// on /pricing/ and 404ed the homepage. The Worker now serves the shell itself.
function spaShellRequest(request: Request): Request {
  const shellUrl = new URL(request.url)
  shellUrl.pathname = '/index.html'
  return new Request(shellUrl.toString(), request)
}

async function fetchStaticMarketingPage(request: Request, url: URL, env: Env): Promise<Response | null> {
  if (!MARKETING_HOSTS.has(url.hostname.toLowerCase())) return null
  const pathname = url.pathname.length > 1 ? url.pathname.replace(/\/+$/, '') : '/'
  const isStaticPrefix = STATIC_MARKETING_PREFIXES.some((prefix) => pathname.startsWith(prefix))
  const isKnownStaticPage = STATIC_MARKETING_PAGES.has(pathname)
  // A missing nested SEO route must not be rewritten to the SPA shell by the
  // single-page-app asset fallback.
  if (isStaticPrefix && !isKnownStaticPage) return new Response('Not Found', { status: 404 })
  if (!isKnownStaticPage) return null
  const assetPath = pathname === '/' ? '/marketing/index.html' : `${pathname}/index.html`
  const assetUrl = new URL(request.url)
  assetUrl.pathname = assetPath
  return env.ASSETS.fetch(new Request(assetUrl.toString(), request))
}

function withSecurityHeaders(response: Response, host: string, pathname: string): Response {
  const headers = new Headers(response.headers)
  headers.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
  headers.set('X-Content-Type-Options', 'nosniff')
  headers.set('X-DNS-Prefetch-Control', 'off')
  headers.set('Origin-Agent-Cluster', '?1')
  // nosemgrep
  // Fixed constant DENY; this value is never derived from request or response data.
  headers.set('X-Frame-Options', 'DENY') // nosemgrep: javascript.express.security.x-frame-options-misconfiguration.x-frame-options-misconfiguration -- fixed constant DENY; never user-controlled.
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  headers.set('Cross-Origin-Opener-Policy', 'same-origin-allow-popups')
  headers.set('X-Permitted-Cross-Domain-Policies', 'none')
  headers.set('Permissions-Policy', 'camera=(self), microphone=(self), geolocation=(self), payment=(self)')
  headers.set('Content-Security-Policy', "default-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; img-src 'self' data: https:; connect-src 'self' https: wss:; script-src 'self' https://www.googletagmanager.com; style-src 'self' https:; style-src-attr 'unsafe-inline'; font-src 'self' data: https:; worker-src 'self' blob: https:; media-src 'self' blob: https:; form-action 'self' https:")
  headers.set('Cross-Origin-Resource-Policy', host === APP_HOST ? 'same-origin' : 'same-site')

  // X-Robots-Tag is a host-level policy and is independent of caching.
  if (host === APP_HOST) headers.set('X-Robots-Tag', 'noindex, nofollow')

  // Content-hashed assets are immutable regardless of host: Vite emits a new
  // filename whenever the contents change, so a cached copy can never be stale.
  // This must be decided BEFORE the app-host branch below, which otherwise
  // stamped `no-store` on every /assets/* request and forced the browser to
  // revalidate the whole JS/CSS bundle on each page load. The SPA shell itself
  // stays `no-store` so a new deployment is picked up immediately.
  if (pathname.startsWith('/assets/')) {
    headers.set('Cache-Control', 'public, max-age=31536000, immutable')
  } else if (host === APP_HOST) {
    headers.set('Cache-Control', 'private, no-cache, no-store, must-revalidate')
  } else if (pathname === '/sw.js') {
    headers.set('Cache-Control', 'public, max-age=0, must-revalidate')
    headers.set('Service-Worker-Allowed', '/')
  } else if (pathname === '/manifest.json') {
    headers.set('Cache-Control', 'public, max-age=86400')
    headers.set('Content-Type', 'application/manifest+json')
  } else if (MARKETING_HOSTS.has(host)) {
    headers.set('Cache-Control', 'public, max-age=300, must-revalidate')
  }

  return new Response(response.body, { status: response.status, statusText: response.statusText, headers })
}

async function isValidHealthcheckToken(provided: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder()
  const [providedHash, expectedHash] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(provided)),
    crypto.subtle.digest('SHA-256', encoder.encode(expected)),
  ])
  const providedBytes = new Uint8Array(providedHash)
  const expectedBytes = new Uint8Array(expectedHash)
  let difference = 0
  for (let index = 0; index < expectedBytes.length; index += 1) {
    difference |= providedBytes[index] ^ expectedBytes[index]
  }
  return difference === 0
}

async function healthcheck(request: Request, env: Env): Promise<Response> {
  const expected = env.HEALTHCHECK_TOKEN
  const authorization = request.headers.get('authorization') ?? ''
  const match = /^Bearer ([A-Za-z0-9._~-]{32,})$/.exec(authorization)
  if (!expected || !match || !(await isValidHealthcheckToken(match[1], expected))) {
    return new Response('Not Found', {
      status: 404,
      headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' },
    })
  }
  return new Response(JSON.stringify({ status: 'ok', worker: 'avenize' }), {
    status: 200,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    },
  })
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url)
    const host = url.hostname.toLowerCase()
    if (url.protocol !== 'https:') return redirect(url, `https://${host}${url.pathname}`)

    // The verifier is deliberately app-host-only and fails closed until a
    // dedicated secret is configured in the Worker environment.
    if (host === APP_HOST && url.pathname === '/_internal/health') {
      if (request.method !== 'GET') {
        return new Response('Not Found', {
          status: 404,
          headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' },
        })
      }
      return healthcheck(request, env)
    }

    if (host === 'www.avenize.com') return redirect(url, `https://avenize.com${url.pathname}`)
    // Paystack may return to the merchant's public callback/home URL when a
    // payment was initiated outside the canonical Avenize checkout. Never
    // strand the customer on marketing: hand the opaque provider reference to
    // the authenticated subscription verifier. The app decides whether it is
    // a valid Avenize transaction; the redirect itself grants nothing.
    if (MARKETING_HOSTS.has(host) && url.pathname === '/' && (url.searchParams.get('reference') || url.searchParams.get('trxref'))) {
      const reference = url.searchParams.get('reference') || url.searchParams.get('trxref')
      const target = new URL(`https://${APP_HOST}/app/subscription`)
      target.searchParams.set('reference', reference!)
      if (url.searchParams.get('provider') === 'paddle') target.searchParams.set('provider', 'paddle')
      if (url.searchParams.get('nativeReturn') === '1') target.searchParams.set('nativeReturn', '1')
      return Response.redirect(target.toString(), 307)
    }
    if (host === 'avenize.com' && isAppPath(url.pathname)) return redirect(url, `https://${APP_HOST}${url.pathname}`)
    if (host === APP_HOST && url.pathname === '/') return redirect(url, `https://${APP_HOST}/app`, 307)

    const staticPage = await fetchStaticMarketingPage(request, url, env)
    // A designated static route must never fall through to the SPA shell: a
    // missing SEO artifact should be a real 404, not an app index.html response.
    if (staticPage) return withSecurityHeaders(staticPage, host, url.pathname)

    // An unknown marketing-host path must be a real 404, never a 200 SPA-shell
    // soft-404 (the asset fallback would answer index.html with `index, follow`
    // for any misspelled URL, which lets search engines index error pages).
    if (MARKETING_HOSTS.has(host) && !isStaticAssetPath(url.pathname)) {
      const pathname = url.pathname.length > 1 ? url.pathname.replace(/\/+$/, '') : '/'
      const isKnownStaticPage = STATIC_MARKETING_PAGES.has(pathname)
      if (!isKnownStaticPage && !isKnownSpaRoute(pathname)) {
        const notFound = new Response('Not Found', { status: 404, headers: { 'Content-Type': 'text/plain; charset=utf-8' } })
        return withSecurityHeaders(notFound, host, url.pathname)
      }
    }

    // App host: this is a SPA. Every non-asset path serves the shell so
    // client-side routes resolve; unknown paths are handled by the app router.
    if (host === APP_HOST && !isStaticAssetPath(url.pathname)) {
      return withSecurityHeaders(await env.ASSETS.fetch(spaShellRequest(request)), host, url.pathname)
    }

    const response = await env.ASSETS.fetch(request)
    return withSecurityHeaders(response, host, url.pathname)
  },
} satisfies ExportedHandler<Env>
