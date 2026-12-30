import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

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
})

const json = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...getCorsHeaders(origin), 'Content-Type': 'application/json' },
  })

async function fetchWithTimeout(
  input: RequestInfo | URL,
  init: RequestInit = {},
  timeoutMs = 10000,
): Promise<Response> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    return await fetch(input, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
  }
}

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin')
  const corsHeaders = getCorsHeaders(origin)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, origin)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) {
    return json({ error: 'Payment verification unavailable' }, 503, origin)
  }

  const admin = createClient(url, serviceKey)

  const token = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const {
    data: { user },
    error: authError,
  } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, origin)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status, origin)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['reference']).length) return json({ error: 'Unknown request fields' }, 400, origin)
  if (typeof body.reference !== 'string' || !body.reference.trim() || body.reference.length > 200) {
    return json({ error: 'reference is required' }, 400, origin)
  }
  const reference = body.reference.trim()

  const { data: ledgerRows, error: ledgerError } = await admin
    .from('payment_transactions')
    .select('id,business_id,status,kind,plan_code,billing_cycle,amount_cents,currency,paid_at,metadata')
    .eq('provider', 'paystack')
    .eq('provider_reference', reference)
    .limit(1)
  if (ledgerError) return json({ error: 'Could not read payment ledger' }, 500, origin)

  const ledger = ledgerRows?.[0]
  if (!ledger) return json({ error: 'Unknown reference' }, 404, origin)

  const { data: membership } = await admin
    .from('staff')
    .select('id')
    .eq('user_id', user.id)
    .eq('business_id', ledger.business_id)
    .eq('active', true)
    .limit(1)
  if (!membership?.length) return json({ error: 'Not authorized' }, 403, origin)

  let verifyRes: Response
  try {
    verifyRes = await fetchWithTimeout(
      `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
      { headers: { Authorization: `Bearer ${secret}` } },
    )
  } catch {
    return json({ error: 'Paystack verification timed out' }, 504, origin)
  }

  const verifyBody = await verifyRes.json().catch(() => null)
  if (!verifyRes.ok || !verifyBody?.status) {
    return json({ error: 'Paystack verification failed' }, 502, origin)
  }

  const p = verifyBody.data || {}
  const providerStatus = String(p.status || '')
  const amount = Number(p.amount || 0)
  const requestedAmount = Number(p.requested_amount || 0)
  const fees = Number(p.fees || 0)
  const currency = String(p.currency || '')

  // Avenize's ledger amount is the amount owed to Avenize (plan + tax).
  // Paystack may add its transaction fee to the customer's checkout total
  // when "Pass fees to customers" is enabled. In that case data.amount is
  // the gross customer charge while data.requested_amount remains Avenize's
  // requested amount. Validate the requested amount, currency, and fee
  // relationship instead of rejecting a legitimate customer-paid fee.
  if (
    requestedAmount !== Number(ledger.amount_cents) ||
    amount < requestedAmount ||
    currency !== String(ledger.currency)
  ) {
    return json({ error: 'Payment amount or currency mismatch', reference }, 409, origin)
  }

  if (providerStatus === 'success') {
    const paidAt = String(p.paid_at || new Date().toISOString())
    const eventId = `verify:${reference}:${providerStatus}`
    const { error: eventError } = await admin.from('payment_webhook_events').insert({
      provider: 'paystack',
      event_id: eventId,
      event_type: 'browser_verification',
      payload: verifyBody.data,
    })
    if (eventError && eventError.code !== '23505') {
      return json({ error: 'Could not record verification event' }, 500, origin)
    }

    const { data: settlement, error: settlementError } = await admin.rpc('settle_provider_payment', {
      p_provider: 'paystack',
      p_provider_reference: reference,
      p_event_id: eventId,
      p_paid_at: paidAt,
      p_amount_cents: amount,
      p_expected_amount_cents: requestedAmount,
      p_currency: currency,
      p_provider_metadata: {
        business_id: ledger.business_id,
        plan_code: ledger.plan_code,
        paystack_status: providerStatus,
        paystack_channel: p.channel ?? null,
        gateway_response: p.gateway_response ?? null,
        fees: p.fees ?? null,
        verification_source: 'browser_return',
        provider_amount: amount,
        provider_currency: currency,
      },
    })
    if (settlementError) {
      await admin.from('payment_webhook_events').update({
        processing_result: 'failed',
        error: settlementError.message,
        processed_at: new Date().toISOString(),
      }).eq('provider', 'paystack').eq('event_id', eventId)
      return json({ error: 'Atomic settlement failed' }, 500, origin)
    }
    return json({
      reference,
      status: settlement?.status ?? 'processed',
      providerStatus,
      kind: ledger.kind,
      planCode: ledger.plan_code,
      billingCycle: ledger.billing_cycle,
      amountCents: ledger.amount_cents,
      currency: ledger.currency,
      paidAt,
    }, 200, origin)
  } else if (['failed', 'abandoned', 'reversed'].includes(providerStatus)) {
    await admin
      .from('payment_transactions')
      .update({
        status: 'failed',
        metadata: {
          ...((ledger.metadata || {}) as Record<string, unknown>),
          paystack_status: providerStatus,
          gateway_response: p.gateway_response ?? null,
          paystack_channel: p.channel ?? null,
          fees: p.fees ?? null,
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
      .neq('status', 'success')
  }

  return json(
    {
      reference,
      status: providerStatus === 'success' ? 'success' : providerStatus || ledger.status,
      providerStatus,
      kind: ledger.kind,
      planCode: ledger.plan_code,
      billingCycle: ledger.billing_cycle,
      amountCents: ledger.amount_cents,
      currency: ledger.currency,
      paidAt: providerStatus === 'success' ? p.paid_at : ledger.paid_at,
    },
    200,
    origin,
  )
})