type AssetsBinding = { fetch: (input: RequestInfo | URL, init?: RequestInit) => Promise<Response> }

type Env = { ASSETS: AssetsBinding }

const APP_PATHS = new Set([
  '/app',
  '/login',
  '/signup',
  '/forgot-password',
  '/update-password',
  '/onboarding',
  '/auth/callback',
])

function redirect(request: Request, hostname: string, pathname: string, status = 302): Response {
  const url = new URL(request.url)
  url.hostname = hostname
  url.pathname = pathname
  return Response.redirect(url.toString(), status)
}

async function serve(request: Request, env: Env): Promise<Response> {
  const response = await env.ASSETS.fetch(request)
  const url = new URL(request.url)
  const headers = new Headers(response.headers)

  headers.set('Strict-Transport-Security', 'max-age=63072000; includeSubDomains')
  headers.set('X-Content-Type-Options', 'nosniff')
  headers.set('X-Frame-Options', 'DENY')
  headers.set('Referrer-Policy', 'strict-origin-when-cross-origin')
  headers.set('Cross-Origin-Opener-Policy', 'same-origin-allow-popups')
  headers.set('X-Permitted-Cross-Domain-Policies', 'none')

  if (url.hostname === 'app.avenize.com') {
    headers.set('X-Robots-Tag', 'noindex, nofollow')
    headers.set('Cache-Control', 'private, no-cache, no-store, must-revalidate')
  } else if (url.pathname.startsWith('/assets/')) {
    headers.set('Cache-Control', 'public, max-age=31536000, immutable')
  }

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url)

    if (url.hostname === 'app.avenize.com' && url.pathname === '/') {
      return redirect(request, 'app.avenize.com', '/app')
    }

    if (url.hostname === 'avenize.com' && [...APP_PATHS].some((path) => url.pathname === path || url.pathname.startsWith(`${path}/`))) {
      return redirect(request, 'app.avenize.com', url.pathname)
    }

    if (url.hostname === 'www.avenize.com' || url.hostname === 'avenize.riverwayse.com') {
      return redirect(request, 'avenize.com', url.pathname, 301)
    }

    return serve(request, env)
  },
} satisfies ExportedHandler<Env>
