const ALLOWED_ORIGINS = new Set([
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])

export function getCorsHeaders(req: Request): Record<string, string> {
  const origin = req.headers.get('Origin')
  const headers: Record<string, string> = {
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Vary': 'Origin',
  }
  // The current response helpers are also used outside the request handler.
  // Emit the canonical production origin only; never reflect an arbitrary Origin.
  if (origin === 'https://avenize.riverwayse.com') {
    headers['Access-Control-Allow-Origin'] = origin
  }
  return headers
}

export function isAllowedOrigin(req: Request): boolean {
  const origin = req.headers.get('Origin')
  return !origin || ALLOWED_ORIGINS.has(origin)
}
