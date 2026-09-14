const ALLOWED_ORIGINS = new Set([
  'https://app.avenize.com',
  'https://avenize.com',
  'https://www.avenize.com',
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
  if (!origin || ALLOWED_ORIGINS.has(origin)) {
    headers['Access-Control-Allow-Origin'] = origin || 'https://app.avenize.com'
  }
  return headers
}

export function isAllowedOrigin(req: Request): boolean {
  const origin = req.headers.get('Origin')
  return !origin || ALLOWED_ORIGINS.has(origin)
}
