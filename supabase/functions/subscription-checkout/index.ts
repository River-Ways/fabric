// RETIRED: subscription-management is the canonical subscription checkout entrypoint.
// The active browser flow uses subscription-management.createCheckout, which
// enforces owner/admin authorization and server-side pricing. Keeping this
// legacy route non-functional prevents lower-privilege staff from using an old
// endpoint to initiate plan changes.
const headers = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers })
  return new Response(JSON.stringify({ error: 'Subscription checkout endpoint retired; use subscription-management.' }), {
    status: 410,
    headers,
  })
})
