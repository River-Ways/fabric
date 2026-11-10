interface Env {
  ASSETS: {
    fetch(request: Request): Promise<Response>
  }
}

const PREVIEW_HEADERS: Record<string, string> = {
  'Cache-Control': 'no-store',
  'Content-Security-Policy': [
    "default-src 'self'",
    "script-src 'self'",
    "style-src 'self' 'unsafe-inline' https:",
    "style-src-attr 'unsafe-inline'",
    "img-src 'self' data: https:",
    "font-src 'self' data: https:",
    "connect-src 'self'",
    "worker-src 'self' blob:",
    "object-src 'none'",
    "base-uri 'self'",
    "frame-ancestors 'none'",
    "form-action 'self'",
    'upgrade-insecure-requests',
  ].join('; '),
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'X-Robots-Tag': 'noindex, nofollow, noarchive',
}

function withPreviewHeaders(response: Response): Response {
  const headers = new Headers(response.headers)
  for (const [name, value] of Object.entries(PREVIEW_HEADERS)) {
    headers.set(name, value)
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return withPreviewHeaders(new Response('Method not allowed', { status: 405 }))
    }

    const url = new URL(request.url)
    if (url.pathname === '/' || url.pathname === '/index.html' || url.pathname === '/marketing/') {
      url.pathname = '/marketing/index.html'
    }

    try {
      const assetRequest = new Request(url.toString(), request)
      return withPreviewHeaders(await env.ASSETS.fetch(assetRequest))
    } catch {
      return withPreviewHeaders(new Response('Preview asset unavailable', { status: 502 }))
    }
  },
}
