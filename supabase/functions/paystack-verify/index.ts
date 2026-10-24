import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { buildVerifiedPaystackSettlementArgs } from '../_shared/paystackSettlement.ts'

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])
const getCorsHeaders = (origin: string | null) => ({
  'Access-Control-Allow-Origin':
    origin && ALLOWED_ORIGINS.has(origin) ? origin : 'https://app.avenize.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  Vary: 'Origin',
  'Cache-Control': 'no-store',
})
const json = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...getCorsHeaders(origin), 'Content-Type': 'application/json' },
  })

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin')
  if (req.method === 'OPTIONS') {
    return new Response(null, { status: 204, headers: getCorsHeaders(origin) })
  }
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, origin)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) {
    return json({ error: 'Payment verification unavailable' }, 503, origin)
  }
  const admin = createClient(url, serviceKey)
  const token = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, origin)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status, origin)
  const requestBody = parsedBody.value
  if (rejectUnknownFields(requestBody, ['reference']).length) {
    return json({ error: 'Unknown request fields' }, 400, origin)
  }
  if (typeof requestBody.reference !== 'string' || !requestBody.reference.trim() ||
      requestBody.reference.length > 200) {
    return json({ error: 'reference is required' }, 400, origin)
  }
  const reference = requestBody.reference.trim()
  const { data: ledger, error: ledgerError } = await admin.from('payment_transactions')
    .select('id,business_id,status,kind,plan_code,billing_cycle,amount_cents,currency,paid_at,metadata')
    .eq('provider', 'paystack').eq('provider_reference', reference).maybeSingle()
  if (ledgerError) return json({ error: 'Could not read payment ledger' }, 503, origin)
  if (!ledger) return json({ error: 'Unknown reference' }, 404, origin)

  const { data: membership, error: membershipError } = await admin.from('staff')
    .select('id').eq('user_id', user.id).eq('business_id', ledger.business_id)
    .eq('active', true).eq('is_active', true).limit(1)
  if (membershipError) return json({ error: 'Membership verification unavailable' }, 503, origin)
  if (!membership?.length) return json({ error: 'Not authorized' }, 403, origin)

  let verificationResponse: Response
  try {
    verificationResponse = await fetch(
      'https://api.paystack.co/transaction/verify/' + encodeURIComponent(reference),
      { headers: { Authorization: 'Bearer ' + secret }, signal: AbortSignal.timeout(10000) },
    )
  } catch {
    return json({ error: 'Paystack verification unavailable' }, 503, origin)
  }
  if (!verificationResponse.ok) {
    return json({ error: 'Paystack verification unavailable' }, 503, origin)
  }
  const body = await verificationResponse.json().catch(() => null)
  if (!body || body.status !== true || !body.data) {
    return json({ error: 'Invalid Paystack verification response' }, 503, origin)
  }
  const providerData = body.data as Record<string, unknown>
  if (providerData.reference !== reference) {
    return json({ error: 'Paystack verification reference mismatch' }, 409, origin)
  }
  const providerStatus = String(providerData.status || '')

  if (providerStatus === 'success') {
    let args
    try {
      args = buildVerifiedPaystackSettlementArgs(reference, providerData, 'browser_return')
    } catch {
      return json({ error: 'Provider verification reference, currency or amount is invalid' }, 409, origin)
    }
    const { data: settlement, error: settlementError } = await admin.rpc(
      'settle_verified_paystack_payment', args,
    )
    if (settlementError || !['settled', 'already_settled'].includes(String(settlement?.status))) {
      return json({ error: 'Payment settlement needs reconciliation; retry verification' }, 503, origin)
    }
    return json({
      reference,
      status: 'success',
      providerStatus,
    providerMode: secret.startsWith('sk_live_') ? 'live' : 'test',
      settlementStatus: settlement.status,
      kind: ledger.kind,
      planCode: ledger.plan_code,
      billingCycle: ledger.billing_cycle,
      amountCents: ledger.amount_cents,
      currency: ledger.currency,
      paidAt: providerData.paid_at ?? ledger.paid_at,
    }, 200, origin)
  }

  if (['failed', 'abandoned', 'reversed', 'cancelled'].includes(providerStatus)) {
    if (ledger.status === 'success') {
      return json({ error: 'Payment provider status conflicts with settled ledger' }, 409, origin)
    }
    const { data: failureRows, error: failureError } = await admin.from('payment_transactions').update({
      status: 'failed',
      metadata: {
        ...(ledger.metadata || {}),
        paystack_status: providerStatus,
        gateway_response: providerData.gateway_response ?? null,
        paystack_channel: providerData.channel ?? null,
        fees: providerData.fees ?? null,
      },
      updated_at: new Date().toISOString(),
    }).eq('id', ledger.id).in('status', ['pending', 'processing']).select('id')
    if (failureError) {
      return json({ error: 'Could not persist payment failure' }, 503, origin)
    }
    if (!failureRows?.length && ledger.status !== 'failed') {
      return json({ error: 'Payment state changed during verification; retry' }, 409, origin)
    }
  }

  return json({
    reference,
    status: providerStatus || ledger.status,
    providerStatus,
    providerMode: secret.startsWith('sk_live_') ? 'live' : 'test',
    kind: ledger.kind,
    planCode: ledger.plan_code,
    billingCycle: ledger.billing_cycle,
    amountCents: ledger.amount_cents,
    currency: ledger.currency,
    paidAt: ledger.paid_at,
  }, 200, origin)
})
