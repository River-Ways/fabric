export interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> }
  META_PIXEL_ID?: string
}

const APP_HOST = 'app.avenize.com'
const MARKETING_HOSTS = new Set(['avenize.com', 'www.avenize.com'])
const LEGACY_HOST = 'avenize.riverwayse.com'
const GOOGLE_TAG_ID = 'G-Y3Z19CEEP8'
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

const PAGE_LOCATION_PARAMS = new Set(['dl', 'dr', 'page_location', 'page_referrer', 'ep.page_location', 'ep.page_referrer'])
const CAMPAIGN_PARAMS = new Set(['utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content', 'gclid', 'gbraid', 'wbraid', 'fbclid'])
const DIRECT_IDENTITY_PARAM = /(^|[._-])(email|phone|first_name|last_name|full_name|name|user_id|uid|uuid|address|postal_code|zip|birthday|ssn)(?:$|[._-])/i

function looksLikeDirectIdentifier(value: string): boolean {
  const candidate = value.trim()
  return candidate.length > 100 ||
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(candidate) ||
    /^\+?\d{7,15}$/.test(candidate) ||
    /^[a-f0-9]{8}-[a-f0-9]{4}-[1-5][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(candidate) ||
    /^[A-Za-z0-9_-]{24,}$/.test(candidate)
}

function sanitizePageLocation(value: string, keepCampaign: boolean): string | null {
  try {
    const parsed = new URL(value)
    if (parsed.protocol !== 'https:') return null
    let pathname = parsed.pathname
    // Signing, invitation, portal, quote and lead routes carry opaque tokens
    // in path segments. Never forward those segments to the measurement vendor.
    const tokenRoutePrefixes = ['/sign/', '/join/', '/portal/', '/quote/', '/lead/']
    const tokenPrefix = tokenRoutePrefixes.find((prefix) => pathname.startsWith(prefix))
    if (tokenPrefix) {
      pathname = tokenPrefix.slice(0, -1) + '/'
    } else {
      pathname = pathname.split('/').map((segment) => {
        if (/^[a-f0-9]{8}-[a-f0-9]{4}-[1-5][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(segment)) return '[redacted]'
        if (/^[A-Za-z0-9_-]{24,}$/.test(segment) || /^\+?\d{7,15}$/.test(segment) || segment.includes('@')) return '[redacted]'
        return segment
      }).join('/')
    }
    const clean = new URL(parsed.origin + pathname)
    if (keepCampaign) {
      for (const [key, entry] of parsed.searchParams.entries()) {
        const normalizedKey = key.toLowerCase()
        if (CAMPAIGN_PARAMS.has(normalizedKey) && (!normalizedKey.startsWith('utm_') || !looksLikeDirectIdentifier(entry))) {
          clean.searchParams.append(key, entry)
        }
      }
    }
    return clean.toString()
  } catch {
    return null
  }
}

function sanitizeMeasurementParams(params: URLSearchParams): void {
  for (const [key, value] of Array.from(params.entries())) {
    const normalized = key.toLowerCase()
    if (PAGE_LOCATION_PARAMS.has(normalized)) {
      const clean = sanitizePageLocation(value, normalized === 'dl' || normalized === 'page_location' || normalized === 'ep.page_location')
      if (clean) params.set(key, clean)
      else params.delete(key)
    } else if (DIRECT_IDENTITY_PARAM.test(normalized)) {
      params.delete(key)
    }
  }
}

function sanitizeMeasurementJson(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sanitizeMeasurementJson)
  if (!value || typeof value !== 'object') return value
  const output: Record<string, unknown> = {}
  for (const [key, entry] of Object.entries(value as Record<string, unknown>)) {
    const normalized = key.toLowerCase()
    if (DIRECT_IDENTITY_PARAM.test(normalized)) continue
    if (PAGE_LOCATION_PARAMS.has(normalized)) {
      const clean = typeof entry === 'string'
        ? sanitizePageLocation(entry, normalized === 'dl' || normalized === 'page_location' || normalized === 'ep.page_location')
        : null
      if (clean) output[key] = clean
      continue
    }
    output[key] = sanitizeMeasurementJson(entry)
  }
  return output
}

async function sanitizeMeasurementBody(request: Request): Promise<string | null> {
  const raw = await request.clone().text()
  if (!raw) return ''
  const contentType = (request.headers.get('content-type') ?? '').split(';')[0].trim().toLowerCase()
  if (contentType === 'application/x-www-form-urlencoded' || contentType === 'text/plain') {
    if (!raw.includes('=')) return null
    const params = new URLSearchParams(raw)
    sanitizeMeasurementParams(params)
    return params.toString()
  }
  if (contentType === 'application/json') {
    try {
      return JSON.stringify(sanitizeMeasurementJson(JSON.parse(raw)))
    } catch {
      return null
    }
  }
  // Unknown encodings are rejected rather than forwarded without inspection.
  return null
}

async function proxyGoogleTagGateway(request: Request, url: URL): Promise<Response> {
  if (!['GET', 'POST', 'HEAD'].includes(request.method)) return new Response('Method Not Allowed', { status: 405, headers: { Allow: 'GET, POST, HEAD' } })
  if (url.pathname === '/metrics/' && url.searchParams.get('id') !== GOOGLE_TAG_ID) return new Response('Not Found', { status: 404 })
  const target = new URL(url.toString())
  target.hostname = 'fps.goog'
  sanitizeMeasurementParams(target.searchParams)

  let body: string | undefined
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    const sanitized = await sanitizeMeasurementBody(request)
    if (sanitized === null) return new Response('Unsupported Measurement Payload', { status: 415 })
    body = sanitized
  }

  // Forward only the small set of request headers the tag gateway needs.
  // Never relay first-party cookies, bearer credentials, caller-supplied
  // forwarding headers, or direct identity fields from the authenticated app.
  const headers = new Headers()
  for (const name of ['accept', 'content-type', 'user-agent']) {
    const value = request.headers.get(name)
    if (value) headers.set(name, value)
  }
  headers.set('X-Gtg-Implementation', 'Snippet')
  headers.set('X-Gtg-Tag-Id', GOOGLE_TAG_ID)

  const init: RequestInit = { method: request.method, headers, redirect: 'manual' }
  if (body !== undefined) init.body = body
  const upstream = await fetch(new Request(target.toString(), init))
  const responseHeaders = new Headers(upstream.headers)
  responseHeaders.set('Cache-Control', 'no-store')
  responseHeaders.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
  responseHeaders.set('X-Content-Type-Options', 'nosniff')
  responseHeaders.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  responseHeaders.delete('Content-Length')
  responseHeaders.delete('Content-Encoding')
  responseHeaders.delete('ETag')
  return new Response(upstream.body, { status: upstream.status, statusText: upstream.statusText, headers: responseHeaders })
}

async function withSecurityHeaders(response: Response, host: string, pathname: string, env: Env): Promise<Response> {
  const headers = new Headers(response.headers)
  headers.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
  headers.set('X-Content-Type-Options', 'nosniff')
  headers.set('X-DNS-Prefetch-Control', 'off')
  headers.set('Origin-Agent-Cluster', '?1')
  headers.set('X-Frame-Options', 'DENY')
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  headers.set('Cross-Origin-Opener-Policy', 'same-origin-allow-popups')
  headers.set('X-Permitted-Cross-Domain-Policies', 'none')
  headers.set('Permissions-Policy', 'camera=(self), microphone=(self), geolocation=(self), payment=(self)')
  headers.set('Content-Security-Policy', "default-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; img-src 'self' data: https:; connect-src 'self' https: wss:; script-src 'self' https://connect.facebook.net; style-src 'self' https:; style-src-attr 'unsafe-inline'; font-src 'self' data: https:; worker-src 'self' blob: https:; media-src 'self' blob: https:; form-action 'self' https:")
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

  let body: BodyInit | null = response.body
  const contentType = headers.get('Content-Type')?.toLowerCase() ?? ''
  const marketingPath = pathname.length > 1 ? pathname.replace(/\/+$/, '') : '/'
  if (MARKETING_HOSTS.has(host) && STATIC_MARKETING_PAGES.has(marketingPath) && response.status === 200 && contentType.includes('text/html')) {
    const html = await response.text()
    if (!html.includes('/marketing-consent.js')) {
      const pixelId = /^\d+$/.test(env.META_PIXEL_ID ?? '') ? env.META_PIXEL_ID : ''
      const pixelMeta = pixelId ? `<meta name="meta-pixel-id" content="${pixelId}">` : ''
      const assets = `${pixelMeta}<link rel="stylesheet" href="/marketing-consent.css"><script src="/marketing-consent.js" defer></script>`
      const withHead = html.replace(/<\/head\s*>/i, assets + '</head>')
      body = withHead === html ? html.replace(/<\/body\s*>/i, assets + '</body>') : withHead
    } else {
      body = html
    }
    // response.text() decodes the body in both branches; upstream byte and
    // validator headers are no longer valid for the reconstructed response.
    headers.delete('Content-Length')
    headers.delete('Content-Encoding')
    headers.delete('ETag')
    headers.delete('Content-MD5')
  }

  return new Response(body, { status: response.status, statusText: response.statusText, headers })
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url)
    const host = url.hostname.toLowerCase()
    if (url.protocol !== 'https:') return redirect(url, `https://${host}${url.pathname}`)

    if (host === LEGACY_HOST) return redirect(url, `https://avenize.com${url.pathname}`)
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

    // Google Tag Gateway is served first-party through /metrics/ on both hosts.
    if ((MARKETING_HOSTS.has(host) || host === APP_HOST) && url.pathname === '/metrics') {
      return redirect(url, `https://${host}/metrics/`, 308)
    }
    if ((MARKETING_HOSTS.has(host) || host === APP_HOST) && url.pathname.startsWith('/metrics/')) {
      return proxyGoogleTagGateway(request, url)
    }

    const staticPage = await fetchStaticMarketingPage(request, url, env)
    // A designated static route must never fall through to the SPA shell: a
    // missing SEO artifact should be a real 404, not an app index.html response.
    if (staticPage) return await withSecurityHeaders(staticPage, host, url.pathname, env)

    // An unknown marketing-host path must be a real 404, never a 200 SPA-shell
    // soft-404 (the asset fallback would answer index.html with `index, follow`
    // for any misspelled URL, which lets search engines index error pages).
    if (MARKETING_HOSTS.has(host) && !isStaticAssetPath(url.pathname)) {
      const pathname = url.pathname.length > 1 ? url.pathname.replace(/\/+$/, '') : '/'
      const isKnownStaticPage = STATIC_MARKETING_PAGES.has(pathname)
      if (!isKnownStaticPage && !isKnownSpaRoute(pathname)) {
        const notFound = new Response('Not Found', { status: 404, headers: { 'Content-Type': 'text/plain; charset=utf-8' } })
        return await withSecurityHeaders(notFound, host, url.pathname, env)
      }
    }

    // App host: this is a SPA. Every non-asset path serves the shell so
    // client-side routes resolve; unknown paths are handled by the app router.
    if (host === APP_HOST && !isStaticAssetPath(url.pathname)) {
      return await withSecurityHeaders(await env.ASSETS.fetch(spaShellRequest(request)), host, url.pathname, env)
    }

    const response = await env.ASSETS.fetch(request)
    return await withSecurityHeaders(response, host, url.pathname, env)
  },
} satisfies ExportedHandler<Env>
