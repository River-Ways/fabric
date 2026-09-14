const ALLOWED_ORIGINS = new Set([
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])

export function getCorsHeaders(_req: Request): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': 'https://app.avenize.com',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Vary': 'Origin',
  }
}

export function isAllowedOrigin(req: Request): boolean {
  const origin = req.headers.get('Origin')
  return !origin || ALLOWED_ORIGINS.has(origin)
}
