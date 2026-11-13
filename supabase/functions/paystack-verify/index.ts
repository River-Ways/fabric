import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { matchesLedgerWithCustomerFee } from '../_shared/paymentsCore.ts'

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
  if (rejectUnknownFields(body, ['reference']).length) {
    return json({ error: 'Unknown request fields' }, 400, origin)
  }
  if (typeof body.reference !== 'string' || !body.reference.trim() || body.reference.length > 200) {
    return json({ error: 'reference is required' }, 400, origin)
  }
  const reference = body.reference.trim()

  const { data: ledgerRows, error: ledgerError } = await admin
    .from('payment_transactions')
    .select('id,business_id,status,kind,plan_code,billing_cycle,amount_cents,currency,paid_at,metadata,settlement_state')
    .eq('provider', 'paystack')
    .eq('provider_reference', reference)
    .limit(1)
  if (ledgerError) return json({ error: 'Could not read payment ledger' }, 500, origin)

  const ledger = ledgerRows?.[0]
  if (!ledger) return json({ error: 'Unknown reference' }, 404, origin)

  const { data: membership, error: membershipError } = await admin
    .from('staff')
    .select('id')
    .eq('user_id', user.id)
    .eq('business_id', ledger.business_id)
    .eq('active', true)
    .eq('is_active', true)
    .limit(2)
  if (membershipError || membership?.length !== 1) {
    return json({ error: 'Not authorized' }, 403, origin)
  }

  let verifyResponse: Response
  try {
    verifyResponse = await fetchWithTimeout(
      `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
      { headers: { Authorization: `Bearer ${secret}` } },
    )
  } catch {
    return json({ error: 'Paystack verification timed out' }, 504, origin)
  }

  const verifyBody = await verifyResponse.json().catch(() => null)
  if (!verifyResponse.ok || !verifyBody?.status) {
    return json({ error: 'Paystack verification failed' }, 502, origin)
  }

  const providerData = verifyBody.data || {}
  const providerStatus = String(providerData.status || '')
  const amount = Number(providerData.amount ?? 0)
  const requestedAmount = Number(providerData.requested_amount ?? 0)
  const currency = String(providerData.currency ?? '')

  if (providerStatus === 'success') {
    const matches = matchesLedgerWithCustomerFee({
      requestedAmount,
      chargedAmount: amount,
      ledgerAmountCents: ledger.amount_cents,
      providerCurrency: currency,
      ledgerCurrency: ledger.currency,
    })
    if (!matches) {
      const { error: mismatchError } = await admin
        .from('payment_transactions')
        .update({
          status: 'failed',
          metadata: {
            ...((ledger.metadata || {}) as Record<string, unknown>),
            settlement_error: 'amount_or_currency_mismatch',
            provider_requested_amount: requestedAmount,
            provider_amount: amount,
            provider_currency: currency,
            verification_source: 'browser_return',
          },
          updated_at: new Date().toISOString(),
        })
        .eq('id', ledger.id)
        .in('status', ['pending', 'processing'])
      if (mismatchError) return json({ error: 'Could not persist payment mismatch' }, 500, origin)
      return json({ error: 'Payment amount or currency mismatch', reference }, 409, origin)
    }

    const paidAt = String(providerData.paid_at || new Date().toISOString())
    const { data: settlement, error: settlementError } = await admin.rpc('settle_paystack_payment', {
      p_reference: reference,
      p_requested_amount_cents: requestedAmount,
      p_provider_amount_cents: amount,
      p_currency: currency,
      p_paid_at: paidAt,
      p_provider_metadata: {
        channel: providerData.channel ?? null,
        fees: providerData.fees ?? null,
        gateway_response: providerData.gateway_response ?? null,
      },
      p_source: 'browser_return',
    })

    if (settlementError) {
      return json({ error: 'Atomic payment settlement failed' }, 500, origin)
    }
    if (!settlement?.ok) {
      return json({ error: settlement?.error ?? 'Settlement rejected' }, 409, origin)
    }

    return json(
      {
        reference,
        status: 'success',
        providerStatus,
        settlement: settlement.idempotent ? 'already_completed' : 'completed',
        kind: ledger.kind,
        planCode: ledger.plan_code,
        billingCycle: ledger.billing_cycle,
        amountCents: ledger.amount_cents,
        currency: ledger.currency,
        paidAt,
      },
      200,
      origin,
    )
  }

  if (['failed', 'abandoned', 'reversed'].includes(providerStatus)) {
    const { error: updateError } = await admin
      .from('payment_transactions')
      .update({
        status: 'failed',
        metadata: {
          ...((ledger.metadata || {}) as Record<string, unknown>),
          paystack_status: providerStatus,
          gateway_response: providerData.gateway_response ?? null,
          paystack_channel: providerData.channel ?? null,
          fees: providerData.fees ?? null,
          verification_source: 'browser_return',
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
      .in('status', ['pending', 'processing'])
    if (updateError) return json({ error: 'Could not record failed payment status' }, 500, origin)
  }

  return json(
    {
      reference,
      status: providerStatus || ledger.status,
      providerStatus,
      kind: ledger.kind,
      planCode: ledger.plan_code,
      billingCycle: ledger.billing_cycle,
      amountCents: ledger.amount_cents,
      currency: ledger.currency,
      paidAt: providerStatus === 'success' ? providerData.paid_at : ledger.paid_at,
    },
    200,
    origin,
  )
})
