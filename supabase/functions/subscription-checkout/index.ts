/**
 * RETIRED endpoint.
 *
 * Superseded by subscription-management. This endpoint is deliberately kept
 * as a 410 response so stale clients cannot create an alternate checkout path.
 */

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])

function corsHeaders(origin: string | null): Record<string, string> {
  return {
    'Access-Control-Allow-Origin': origin && ALLOWED_ORIGINS.has(origin) ? origin : 'https://app.avenize.com',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
    'Vary': 'Origin',
  }
}

Deno.serve((req) => {
  const headers = corsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers })
  return new Response(
    JSON.stringify({ error: 'Gone', message: 'RETIRED: use subscription-management createCheckout instead.' }),
    { status: 410, headers: { ...headers, 'Content-Type': 'application/json' } },
  )
})
