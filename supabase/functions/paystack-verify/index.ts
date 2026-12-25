import { createClient, type SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import {
  applyConversionClaim,
  evaluateConversionFromRecords,
  type ConversionClaimResult,
  type ConversionVerdict,
} from '../_shared/paymentsCore.ts'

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

/**
 * Resolve the Ads Gate conversion verdict from persisted evidence, then claim
 * the durable conversion identity.
 *
 * Reads the SETTLED ledger row (not the caller's copy), the effective
 * entitlement for the ledger's business, and the subscription that produced it.
 * The browser receives this verdict and may only obey it — it can neither
 * compute nor override eligibility.
 *
 * The claim happens ONLY after eligibility passes, so a blocked conversion never
 * consumes the identity and a later legitimate retry can still convert. If the
 * claim cannot be performed the conversion is suppressed (fail closed): emitting
 * without a durable identity is exactly the duplicate-reporting defect F-02
 * removes.
 */
async function resolveConversionVerdict(
  admin: SupabaseClient,
  ledgerId: string,
  ledgerBusinessId: string,
  reference: string,
  providerStatus: string,
): Promise<ConversionVerdict> {
  const [settledResult, entitlementResult, subscriptionResult] = await Promise.all([
    admin
      .from('payment_transactions')
      .select('business_id,status,kind,plan_code,currency,amount_cents')
      .eq('id', ledgerId)
      .maybeSingle(),
    admin
      .from('business_entitlements')
      .select('business_id,plan')
      .eq('business_id', ledgerBusinessId)
      .maybeSingle(),
    admin
      .from('business_subscriptions')
      .select('status,plan_code,last_payment_reference,next_billing_date')
      .eq('business_id', ledgerBusinessId)
      .maybeSingle(),
  ])

  const settled = settledResult.data
  const entitlement = entitlementResult.data
  const subscription = subscriptionResult.data

  const verdict = evaluateConversionFromRecords(
    { settled, entitlement, subscription },
    { reference, providerStatus, nowIso: new Date().toISOString() },
  )

  if (!verdict.eligible || verdict.valueCents == null || !verdict.currency) {
    return applyConversionClaim(verdict, null, ledgerBusinessId)
  }

  const { data, error } = await admin.rpc('claim_purchase_conversion', {
    p_business_id: ledgerBusinessId,
    p_provider: 'paystack',
    p_reference: reference,
    p_plan_code: settled?.plan_code ?? null,
    p_value_cents: verdict.valueCents,
    p_currency: verdict.currency,
    p_claimed_by: 'paystack-verify',
  })

  if (error) {
    // Most likely the F-02 migration is not applied yet. Fail closed and make it
    // visible rather than reporting an unverified duplicate.
    console.error('[ads-gate] conversion claim failed', { reference, error: error.message })
    return applyConversionClaim(verdict, null, ledgerBusinessId)
  }

  return applyConversionClaim(verdict, data as ConversionClaimResult, ledgerBusinessId)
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

    let claimed = Boolean(pendingClaim.data?.length)

    if (!claimed && ledger.status === 'processing') {
      const processingClaim = await admin
        .from('payment_transactions')
        .update(settlement)
        .eq('id', ledger.id)
        .eq('status', 'processing')
        .select('id')
      claimed = Boolean(processingClaim.data?.length)
    }

    if (claimed) {
      if (ledger.kind === 'subscription' || ledger.kind === 'subscription_checkout') {
        const planName = String(
          (ledger.metadata as Record<string, unknown> | null)?.plan_name ||
            ledger.plan_code ||
            'Subscription',
        )
        const days = ledger.billing_cycle === 'yearly' ? 365 : 30
        const next = new Date(Date.now() + days * 86400000).toISOString()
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
          const { data: invoice } = await admin
            .from('invoices')
            .select('id,total,amount_paid')
            .eq('id', invoiceId)
            .eq('business_id', ledger.business_id)
            .maybeSingle()
          if (invoice) {
            const paid = Number(invoice.amount_paid || 0) + Number(ledger.amount_cents) / 100
            const balance = Math.max(0, Number(invoice.total) - paid)
            const { error } = await admin
              .from('invoices')
              .update({
                amount_paid: paid,
                balance,
                status: balance <= 0.01 ? 'paid' : 'partially_paid',
                updated_at: new Date().toISOString(),
              })
              .eq('id', invoiceId)
              .eq('business_id', ledger.business_id)
            if (error) return json({ error: 'Could not update invoice' }, 500, origin)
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

  // Ads Gate: eligibility is decided here, from persisted evidence, and returned
  // with the verdict. The client must not report a purchase without it.
  const conversion = await resolveConversionVerdict(
    admin,
    ledger.id,
    ledger.business_id,
    reference,
    providerStatus,
  )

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
      conversion,
    },
    200,
    origin,
  )
})