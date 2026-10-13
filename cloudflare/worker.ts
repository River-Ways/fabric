export interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> }
}

const APP_HOST = 'app.avenize.com'
const MARKETING_HOSTS = new Set(['avenize.com', 'www.avenize.com'])
const LEGACY_HOST = 'avenize.riverwayse.com'
const APP_PATHS = new Set([
  '/app', '/login', '/signup', '/forgot-password', '/update-password',
  '/onboarding', '/auth/callback',
])
const STATIC_MARKETING_PREFIXES = ['/answers/', '/alternatives/', '/compare/']
const STATIC_MARKETING_PAGES = new Set([
  '/', '/pricing', '/security',
  '/features/crm', '/features/finance', '/features/inventory',
  '/features/accounting', '/features/people', '/features/projects',
  '/features/tasks', '/features/automations',
  '/answers', '/alternatives', '/compare',
  '/alternatives/zoho', '/alternatives/hubspot', '/alternatives/odoo',
  '/alternatives/monday', '/alternatives/clickup', '/alternatives/asana',
  '/alternatives/salesforce',
  '/answers/what-is-avenize', '/answers/business-operating-system',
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
  headers.set('X-Frame-Options', 'DENY')
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  headers.set('Cross-Origin-Opener-Policy', 'same-origin-allow-popups')
  headers.set('X-Permitted-Cross-Domain-Policies', 'none')
  headers.set('Permissions-Policy', 'camera=(self), microphone=(self), geolocation=(self), payment=(self)')
  headers.set('Content-Security-Policy', "default-src 'self'; base-uri 'none'; object-src 'none'; frame-ancestors 'none'; img-src 'self' data: https:; connect-src 'self' https: wss:; script-src 'self' https://www.googletagmanager.com; style-src 'self' https:; style-src-attr 'unsafe-inline'; font-src 'self' data: https:; worker-src 'self' blob: https:; media-src 'self' blob: https:; form-action 'self' https:")
  headers.set('Cross-Origin-Resource-Policy', host === APP_HOST ? 'same-origin' : 'same-site')

  if (host === APP_HOST) {
    headers.set('X-Robots-Tag', 'noindex, nofollow')
    headers.set('Cache-Control', 'private, no-cache, no-store, must-revalidate')
  } else if (pathname.startsWith('/assets/')) {
    headers.set('Cache-Control', 'public, max-age=31536000, immutable')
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

    const staticPage = await fetchStaticMarketingPage(request, url, env)
    // A designated static route must never fall through to the SPA shell: a
    // missing SEO artifact should be a real 404, not an app index.html response.
    if (staticPage) return withSecurityHeaders(staticPage, host, url.pathname)

    const response = await env.ASSETS.fetch(request)
    return withSecurityHeaders(response, host, url.pathname)
  },
} satisfies ExportedHandler<Env>
