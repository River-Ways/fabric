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
    const metadata = {
      ...((ledger.metadata || {}) as Record<string, unknown>),
      paystack_status: 'success',
      paystack_channel: p.channel ?? null,
      gateway_response: p.gateway_response ?? null,
      fees: p.fees ?? null,
      verification_source: 'browser_return',
    }

    // Atomic claim: exactly one caller may move a ledger row to `success`. A
    // webhook and this browser return can race, and without the claim both would
    // settle, double-counting subscription payments and invoice amounts.
    const settlement = {
      status: 'success',
      verified_at: new Date().toISOString(),
      paid_at: paidAt,
      metadata,
      updated_at: new Date().toISOString(),
    }

    const pendingClaim = await admin
      .from('payment_transactions')
      .update(settlement)
      .eq('id', ledger.id)
      .eq('status', 'pending')
      .select('id')

    if (pendingClaim.error) {
      return json({ error: 'Could not claim payment settlement' }, 500, origin)
    }
    let claimed = Boolean(pendingClaim.data?.length)
    let latestLedgerStatus = ledger.status

    if (!claimed && ledger.status === 'processing') {
      const processingClaim = await admin
        .from('payment_transactions')
        .update(settlement)
        .eq('id', ledger.id)
        .eq('status', 'processing')
        .select('id')
      if (processingClaim.error) {
        return json({ error: 'Could not claim processing payment' }, 500, origin)
      }
      claimed = Boolean(processingClaim.data?.length)
    }

    if (!claimed) {
      const { data: latestLedger, error: latestLedgerError } = await admin
        .from('payment_transactions')
        .select('status')
        .eq('id', ledger.id)
        .maybeSingle()
      if (latestLedgerError) {
        return json({ error: 'Could not re-read payment ledger' }, 500, origin)
      }
      latestLedgerStatus = String(latestLedger?.status || ledger.status)

      if (latestLedgerStatus === 'success') {
        claimed = true
      } else if (latestLedgerStatus === 'processing') {
        const retryClaim = await admin
          .from('payment_transactions')
          .update(settlement)
          .eq('id', ledger.id)
          .eq('status', 'processing')
          .select('id')
        if (retryClaim.error) {
          return json({ error: 'Could not recover processing payment' }, 500, origin)
        }
        claimed = Boolean(retryClaim.data?.length)
        if (!claimed) {
          const { data: reread, error: rereadError } = await admin
            .from('payment_transactions')
            .select('status')
            .eq('id', ledger.id)
            .maybeSingle()
          if (rereadError) {
            return json({ error: 'Could not confirm payment settlement state' }, 500, origin)
          }
          latestLedgerStatus = String(reread?.status || latestLedgerStatus)
          claimed = latestLedgerStatus === 'success'
        }
      }
    }

    // A success ledger row may have been committed before a prior caller
    // failed during accounting/subscription side effects. Re-run the shared
    // idempotent settlement path so the browser return can recover it safely.
    const shouldSettle = claimed || latestLedgerStatus === 'success'

    if (!shouldSettle) {
      if (latestLedgerStatus === 'failed') {
        return json({ error: 'Payment is marked failed and requires reconciliation', reference }, 409, origin)
      }
      return json({ error: 'Payment settlement is still being processed', reference, status: latestLedgerStatus }, 202, origin)
    }

    if (shouldSettle) {
      if (ledger.kind === 'subscription' || ledger.kind === 'subscription_checkout') {
        const planName = String(
          (ledger.metadata as Record<string, unknown> | null)?.plan_name ||
            ledger.plan_code ||
            'Subscription',
        )
        const nextDate = new Date(paidAt)
        if (ledger.billing_cycle === 'yearly') {
          nextDate.setFullYear(nextDate.getFullYear() + 1)
        } else {
          nextDate.setMonth(nextDate.getMonth() + 1)
        }
        const next = nextDate.toISOString()
        const baseAmountCents = Number(
          (ledger.metadata as Record<string, unknown> | null)?.base_amount_cents ||
            ledger.amount_cents,
        )

        const { data: subscription, error: subError } = await admin
          .from('business_subscriptions')
          .upsert(
            {
              business_id: ledger.business_id,
              provider: 'paystack',
              plan_code: ledger.plan_code,
              plan_name: planName,
              status: 'active',
              billing_cycle: ledger.billing_cycle,
              amount_cents: baseAmountCents,
              currency: ledger.currency,
              next_billing_date: next,
              trial_ends_at: null,
              cancelled_at: null,
              last_payment_reference: reference,
            },
            { onConflict: 'business_id' },
          )
          .select()
          .single()
        if (subError) return json({ error: 'Could not activate subscription' }, 500, origin)

        const { data: existingPayment } = await admin
          .from('subscription_payments')
          .select('id')
          .eq('provider_payment_id', reference)
          .maybeSingle()
        if (!existingPayment) {
          const { error } = await admin.from('subscription_payments').insert({
            business_id: ledger.business_id,
            subscription_id: subscription.id,
            provider: 'paystack',
            provider_payment_id: reference,
            amount_cents: ledger.amount_cents,
            currency: ledger.currency,
            status: 'successful',
            description: `${planName} plan (${ledger.billing_cycle})`,
            paid_at: paidAt,
          })
          if (error && error.code !== '23505') {
            return json({ error: 'Could not record subscription payment' }, 500, origin)
          }
        }
      } else {
        const invoiceId = String(
          (ledger.metadata as Record<string, unknown> | null)?.invoice_id || '',
        )
        if (invoiceId) {
          const { data: settlement, error: settlementError } = await admin.rpc(
            'record_invoice_payment',
            {
              p_invoice_id: invoiceId,
              p_amount: Number(ledger.amount_cents) / 100,
              p_payment_method: 'paystack',
              p_reference: reference,
              p_business_id: ledger.business_id,
            },
          )
          if (settlementError || !settlement?.ok) {
            return json(
              { error: settlementError?.message || settlement?.error || 'Could not settle invoice' },
              500,
              origin,
            )
          }
        }

        const { data: existingAccounting } = await admin
          .from('payments')
          .select('id')
          .eq('business_id', ledger.business_id)
          .eq('reference', reference)
          .maybeSingle()
        if (!existingAccounting) {
          const { error } = await admin.from('payments').insert({
            business_id: ledger.business_id,
            date: paidAt.slice(0, 10),
            amount: Number(ledger.amount_cents) / 100,
            type: 'receive',
            method: 'paystack',
            description: 'Paystack customer payment',
            reference,
            status: 'completed',
            allocation_status: 'allocated',
            invoice_id: invoiceId || null,
            provider: 'paystack',
            currency: ledger.currency,
            provider_reference: reference,
            payment_type: 'invoice',
            payment_method: 'paystack',
            idempotency_key: `paystack:${reference}`,
          })
          if (error && error.code !== '23505') {
            return json({ error: 'Could not record accounting payment' }, 500, origin)
          }
        }
      }
    }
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