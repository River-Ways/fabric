export interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> }
}

const APP_HOST = 'app.avenize.com'
const MARKETING_HOSTS = new Set(['avenize.com', 'www.avenize.com'])
const LEGACY_HOST = 'avenize.riverwayse.com'

function redirect(url: URL, destination: string, status = 308): Response {
  const target = new URL(destination)
  target.search = url.search
  return Response.redirect(target.toString(), status)
}

function withSecurityHeaders(response: Response, host: string, pathname: string): Response {
  const headers = new Headers(response.headers)
  headers.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
  headers.set('X-Content-Type-Options', 'nosniff')
  headers.set('X-Frame-Options', 'DENY')
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  headers.set('Cross-Origin-Opener-Policy', 'same-origin-allow-popups')
  headers.set('Cross-Origin-Resource-Policy', host === APP_HOST ? 'same-origin' : 'same-site')
  headers.set('X-Permitted-Cross-Domain-Policies', 'none')
  headers.set('Permissions-Policy', 'camera=(self), microphone=(self), geolocation=(self), payment=(self)')
  headers.set('Content-Security-Policy-Report-Only', "default-src 'self'; base-uri 'self'; object-src 'none'; frame-ancestors 'none'; img-src 'self' data: https:; connect-src 'self' https: wss:; script-src 'self' 'unsafe-inline' https:; style-src 'self' 'unsafe-inline' https:; font-src 'self' data: https:; worker-src 'self' blob: https:; media-src 'self' blob: https:")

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
  }

  return new Response(response.body, { status: response.status, statusText: response.statusText, headers })
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url)
    const host = url.hostname.toLowerCase()

    if (host === LEGACY_HOST || host === 'www.avenize.com') {
      return redirect(url, `https://avenize.com${url.pathname}`)
    }

    if (MARKETING_HOSTS.has(host) && url.pathname.startsWith('/app')) {
      return Response.redirect(`https://${APP_HOST}${url.pathname}${url.search}`, 308)
    }

    if (host === APP_HOST && url.pathname === '/') {
      return Response.redirect(`https://${APP_HOST}/app${url.search}`, 307)
    }

    const response = await env.ASSETS.fetch(request)
    return withSecurityHeaders(response, host, url.pathname)
  },
} satisfies ExportedHandler<Env>
