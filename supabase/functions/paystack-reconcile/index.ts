import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { buildVerifiedPaystackSettlementArgs } from '../_shared/paystackSettlement.ts'

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), {
    status, headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })

async function verifyPaystack(reference: string, secret: string): Promise<Record<string, unknown>> {
  const response = await fetch(
    'https://api.paystack.co/transaction/verify/' + encodeURIComponent(reference),
    { headers: { Authorization: 'Bearer ' + secret }, signal: AbortSignal.timeout(10000) },
  )
  if (!response.ok) throw new Error('Paystack verification temporarily unavailable')
  const body = await response.json().catch(() => null)
  if (!body || body.status !== true || !body.data || typeof body.data !== 'object') {
    throw new Error('Invalid Paystack verification response')
  }
  return body.data as Record<string, unknown>
}

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, corsHeaders)
  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) {
    return json({ error: 'Payment reconciliation unavailable' }, 503, corsHeaders)
  }
  const token = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const admin = createClient(url, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const { data: memberships, error: staffError } = await admin.from('staff')
    .select('role,business_id').eq('user_id', user.id).eq('active', true).eq('is_active', true)
    .in('role', ['owner', 'admin']).limit(1)
  if (staffError) return json({ error: 'Membership verification unavailable' }, 503, corsHeaders)
  const staff = memberships?.[0]
  if (!staff?.business_id) {
    return json({ error: 'Only a business owner or admin can reconcile payments' }, 403, corsHeaders)
  }

  const parsed = await parseStrictJsonObject(req)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, corsHeaders)
  const body = parsed.value
  if (rejectUnknownFields(body, ['reference', 'testReference', 'planCode', 'billingCycle', 'currency']).length) {
    return json({ error: 'Unknown reconciliation request fields' }, 400, corsHeaders)
  }
  const reference = typeof body.reference === 'string' ? body.reference.trim() : ''
  const testReference = typeof body.testReference === 'string' ? body.testReference.trim() : ''
  if (reference.length > 200 || testReference.length > 200) {
    return json({ error: 'Reference too long' }, 400, corsHeaders)
  }
  if (reference && testReference) return json({ error: 'Choose one reference' }, 400, corsHeaders)

  if (testReference) {
    let p: Record<string, unknown>
    try { p = await verifyPaystack(testReference, secret) }
    catch { return json({ error: 'Could not verify the Paystack test reference' }, 503, corsHeaders) }
    if (p.reference !== testReference) return json({ error: 'Provider reference mismatch' }, 409, corsHeaders)
    const payerEmail = String((p.customer as Record<string, unknown> | undefined)?.email || '').trim().toLowerCase()
    const userLookup = await admin.auth.admin.getUserById(user.id)
    const staffEmail = String(userLookup.data.user?.email || '').trim().toLowerCase()
    if (!payerEmail || !staffEmail || payerEmail !== staffEmail) {
      return json({ error: 'Test payment payer email does not match the authenticated account' }, 403, corsHeaders)
    }
    return json({
      reference: testReference,
      status: p.status === 'success' ? 'success' : 'not_success',
      providerStatus: String(p.status || 'unknown'),
      amount: p.amount ?? 0,
      requestedAmount: p.requested_amount ?? 0,
      currency: p.currency ?? '',
      paidAt: p.paid_at ?? null,
      channel: p.channel ?? null,
    }, 200, corsHeaders)
  }

  // External Paystack payment links are never auto-enrolled. This explicit
  // owner/admin bridge uses server pricing, verified identity and the SAME
  // atomic settlement as the canonical browser return and signed webhook.
  if (reference) {
    const plan = typeof body.planCode === 'string' ? body.planCode.trim() : ''
    const cycle = body.billingCycle === 'yearly' ? 'yearly' : 'monthly'
    const currency = body.currency === 'USD' ? 'USD' : 'NGN'
    if (!['starter', 'team', 'business', 'pro', 'scale'].includes(plan)) {
      return json({ error: 'Valid planCode is required for external reconciliation' }, 400, corsHeaders)
    }
    const { data: basePrice, error: priceError } = await admin.rpc(
      currency === 'USD' ? 'plan_price_usd_cents' : 'plan_price_cents',
      { p_plan_code: plan, p_billing_cycle: cycle },
    )
    if (priceError || !basePrice) {
      return json({ error: 'Could not resolve server-side plan price' }, 503, corsHeaders)
    }
    const expected = Number(basePrice) + (currency === 'NGN' ? Math.round(Number(basePrice) * 0.075) : 0)
    if (!Number.isSafeInteger(expected) || expected <= 0) {
      return json({ error: 'Invalid configured plan price' }, 503, corsHeaders)
    }
    let p: Record<string, unknown>
    try { p = await verifyPaystack(reference, secret) }
    catch { return json({ error: 'Could not verify external Paystack reference' }, 503, corsHeaders) }

    let settlementArgs
    try {
      settlementArgs = buildVerifiedPaystackSettlementArgs(reference, p, 'external_reconciliation')
    } catch {
      return json({ error: 'External reference is not a valid successful payment' }, 409, corsHeaders)
    }
    if (settlementArgs.p_requested_amount_cents !== expected ||
        settlementArgs.p_currency !== currency) {
      return json({ error: 'External payment does not match the server-side plan price' }, 409, corsHeaders)
    }
    const payerEmail = String((p.customer as Record<string, unknown> | undefined)?.email || '').trim().toLowerCase()
    const userLookup = await admin.auth.admin.getUserById(user.id)
    const staffEmail = String(userLookup.data.user?.email || '').trim().toLowerCase()
    if (!payerEmail || !staffEmail || payerEmail !== staffEmail) {
      return json({ error: 'External payment payer email must match the account' }, 403, corsHeaders)
    }

    const { data: existing, error: existingError } = await admin.from('payment_transactions')
      .select('id,status,business_id,plan_code,billing_cycle,amount_cents,currency,metadata')
      .eq('provider', 'paystack').eq('provider_reference', reference).maybeSingle()
    if (existingError) return json({ error: 'Could not read payment ledger' }, 503, corsHeaders)
    if (existing) {
      // Allows retry after a transient settlement failure, but never claiming
      // another organization's reference or hijacking a regular checkout.
      if (existing.business_id !== staff.business_id ||
          !['pending', 'processing'].includes(existing.status) ||
          existing.metadata?.external_reconciliation !== true ||
          existing.plan_code !== plan || existing.billing_cycle !== cycle ||
          existing.currency !== currency || Number(existing.amount_cents) !== expected) {
        return json({ error: 'Reference already exists in the payment ledger' }, 409, corsHeaders)
      }
    } else {
      const { error: insertError } = await admin.from('payment_transactions').insert({
        business_id: staff.business_id,
        user_id: user.id,
        provider: 'paystack',
        provider_reference: reference,
        kind: 'subscription_checkout',
        plan_code: plan,
        billing_cycle: cycle,
        amount_cents: expected,
        currency,
        status: 'pending',
        metadata: {
          kind: 'subscription_checkout',
          external_reconciliation: true,
          source: 'paystack_external_payment_link',
          payer_email: payerEmail,
        },
      })
      if (insertError) {
        return json({ error: 'Could not prepare verified payment ledger; retry reconciliation' }, 503, corsHeaders)
      }
    }
    const { data: settlement, error: settlementError } = await admin.rpc(
      'settle_verified_paystack_payment', settlementArgs,
    )
    if (settlementError || !['settled', 'already_settled'].includes(String(settlement?.status))) {
      return json({ error: 'Payment settlement incomplete; retry reconciliation' }, 503, corsHeaders)
    }
    return json({
      reference, status: 'success', settlementStatus: settlement.status,
      externalReconciliation: true, planCode: plan, billingCycle: cycle,
      currency, amountCents: expected,
    }, 200, corsHeaders)
  }

  const { data: rows, error: readError } = await admin.from('payment_transactions')
    .select('id,provider_reference,status,amount_cents,currency,kind,plan_code,billing_cycle,business_id,metadata')
    .eq('provider', 'paystack').eq('business_id', staff.business_id)
    .eq('status', 'processing').order('created_at', { ascending: false }).limit(50)
  if (readError) return json({ error: 'Could not read unsettled payments' }, 503, corsHeaders)

  const results: Record<string, unknown>[] = []
  for (const tx of rows || []) {
    try {
      const p = await verifyPaystack(tx.provider_reference, secret)
      const status = String(p.status || 'unknown')
      if (status === 'success') {
        const args = buildVerifiedPaystackSettlementArgs(tx.provider_reference, p, 'reconciliation')
        const { data: settlement, error: settlementError } = await admin.rpc(
          'settle_verified_paystack_payment', args,
        )
        if (settlementError || !['settled', 'already_settled'].includes(String(settlement?.status))) {
          results.push({ reference: tx.provider_reference, status: 'error', error: 'Settlement not committed' })
        } else {
          results.push({ reference: tx.provider_reference, status: 'success', providerStatus: status })
        }
      } else if (['failed', 'abandoned', 'reversed', 'cancelled'].includes(status)) {
        if (p.reference !== tx.provider_reference) {
          results.push({ reference: tx.provider_reference, status: 'error', error: 'Reference mismatch' })
          continue
        }
        const { data: failureRows, error: failureError } = await admin.from('payment_transactions').update({
          status: 'failed',
          metadata: { ...(tx.metadata || {}), reconciled: true, provider_status: status },
          updated_at: new Date().toISOString(),
        }).eq('id', tx.id).eq('status', 'processing').select('id')
        if (failureError || !failureRows?.length) {
          results.push({ reference: tx.provider_reference, status: 'error', error: 'Failure update unavailable' })
        } else {
          results.push({ reference: tx.provider_reference, status: 'failed', providerStatus: status })
        }
      } else {
        results.push({ reference: tx.provider_reference, status: 'unchanged', providerStatus: status })
      }
    } catch {
      results.push({ reference: tx.provider_reference, status: 'error', error: 'Provider verification unavailable' })
    }
  }
  return json({ checked: rows?.length || 0, results }, 200, corsHeaders)
})
