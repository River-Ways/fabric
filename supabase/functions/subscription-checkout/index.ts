/**
 * RETIRED endpoint.
 *
 * Superseded by `subscription-management` (createCheckout), which is the single
 * canonical checkout entrypoint: owner/admin gated, server-priced from
 * `plan_price_cents`, and ledger-backed before provider initialization.
 *
 * This function duplicated checkout initialization with its own price table and
 * is permanently disabled so it cannot act as an alternate payment entrypoint.
 * It returns 410 Gone to every caller.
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
