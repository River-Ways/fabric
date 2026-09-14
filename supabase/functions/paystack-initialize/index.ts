// RETIRED: subscription-checkout is the canonical subscription payment entrypoint.
// This legacy function is intentionally non-functional so an old deployed route
// cannot accept client-controlled payment amounts or plan metadata.
const headers = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers })
  return new Response(JSON.stringify({ error: 'Payment initialization endpoint retired; use subscription-checkout.' }), {
    status: 410,
    headers,
  })
})
