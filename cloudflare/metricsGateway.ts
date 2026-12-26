import {
  buildGatewayTarget,
  GOOGLE_TAG_ID,
  sanitizeMeasurementBody,
} from '../api/lib/measurementPrivacy.js'

const MAX_BODY_BYTES = 1_000_000

function errorResponse(status: number, message: string, extraHeaders: Record<string, string> = {}): Response {
  const headers = new Headers({
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'X-Robots-Tag': 'noindex, nofollow',
    ...extraHeaders,
  })
  return new Response(message, { status, headers })
}

/**
 * First-party Google Tag Gateway for the Cloudflare production Worker.
 * The browser can only address /metrics/*; upstream origin is fixed to fps.goog.
 * Identity-bearing fields and page locations are sanitized before forwarding.
 */
export async function handleMetricsGateway(
  request: Request,
  fetcher: typeof fetch = fetch,
): Promise<Response> {
  const method = request.method.toUpperCase()
  if (!['GET', 'POST', 'HEAD'].includes(method)) {
    return errorResponse(405, 'Method Not Allowed', { Allow: 'GET, POST, HEAD' })
  }

  let incomingUrl: URL
  try {
    incomingUrl = new URL(request.url)
  } catch {
    return errorResponse(400, 'Bad Request')
  }

  if (!incomingUrl.pathname.startsWith('/metrics/')) return errorResponse(404, 'Not Found')

  // Build the same validated fixed-origin target used by the legacy API
  // handler, but derive the path from the request pathname rather than a
  // Vercel rewrite parameter that does not exist on the Cloudflare Worker.
  const gatewayUrl = new URL(incomingUrl.toString())
  gatewayUrl.searchParams.set('path', incomingUrl.pathname)
  const target = buildGatewayTarget(gatewayUrl)
  if (!target) return errorResponse(404, 'Not Found')

  let body: string | undefined
  if (method !== 'GET' && method !== 'HEAD') {
    let raw: string
    try {
      const bytes = await request.arrayBuffer()
      if (bytes.byteLength > MAX_BODY_BYTES) return errorResponse(413, 'Payload Too Large')
      raw = new TextDecoder().decode(bytes)
    } catch {
      return errorResponse(400, 'Bad Request')
    }
    body = sanitizeMeasurementBody(raw, request.headers.get('content-type') ?? '')
    if (body === null) return errorResponse(415, 'Unsupported Measurement Payload')
  }

  // Deliberately forward only the minimal measurement headers. Never forward
  // cookies, authorization, origin, referrer, caller IP or forwarding headers.
  const headers = new Headers()
  for (const name of ['accept', 'content-type', 'user-agent']) {
    const value = request.headers.get(name)
    if (value) headers.set(name, value)
  }
  headers.set('X-Gtg-Implementation', 'Snippet')
  headers.set('X-Gtg-Tag-Id', GOOGLE_TAG_ID)

  try {
    const init: RequestInit = { method, headers, redirect: 'manual' }
    if (body !== undefined) init.body = body
    const upstream = await fetcher(target.toString(), init)
    if (upstream.status >= 300 && upstream.status < 400) {
      return errorResponse(502, 'Measurement Gateway Redirect Rejected')
    }

    const responseHeaders = new Headers({
      'Cache-Control': 'no-store',
      'Strict-Transport-Security': 'max-age=63072000; includeSubDomains',
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'strict-origin-when-cross-origin',
      'X-Robots-Tag': 'noindex, nofollow',
    })
    const contentType = upstream.headers.get('content-type')
    if (contentType) responseHeaders.set('Content-Type', contentType)

    return new Response(method === 'HEAD' ? null : upstream.body, {
      status: upstream.status,
      headers: responseHeaders,
    })
  } catch {
    return errorResponse(502, 'Measurement Gateway Unavailable')
  }
}
