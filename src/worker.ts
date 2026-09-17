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

    return env.ASSETS.fetch(request)
  },
} satisfies ExportedHandler<Env>
