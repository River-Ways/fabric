/**
 * RETIRED endpoint.
 *
 * Checkout initialization is owned by `subscription-management` (createCheckout),
 * which derives the price server-side from `plan_price_cents` and records a
 * pending row in the payment ledger before contacting the provider.
 *
 * This function previously accepted a client-supplied `amount_kobo` and created
 * a ledger row for it. It is permanently disabled rather than kept as an
 * alternative entrypoint, and returns 410 Gone to every caller.
 */
import { getCorsHeaders } from '../_shared/security.ts'

Deno.serve((req) => {
  const headers = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers })
  }

  return new Response(
    JSON.stringify({
      error: 'Gone',
      message:
        'RETIRED: use subscription-management createCheckout instead.',
    }),
    { status: 410, headers: { ...headers, 'Content-Type': 'application/json' } },
  )
})
