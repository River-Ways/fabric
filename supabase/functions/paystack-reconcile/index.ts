import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { matchesLedgerWithCustomerFee } from '../_shared/paymentsCore.ts'

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, corsHeaders)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Payments are not configured' }, 503, corsHeaders)

  const auth = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const admin = createClient(url, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(auth)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const parsedBody = await req.json().catch(() => null)
  if (!parsedBody || typeof parsedBody !== 'object' || Array.isArray(parsedBody)) {
    return json({ error: 'Request body must be a JSON object' }, 400, corsHeaders)
  }
  const body = parsedBody as Record<string, unknown>
  const requestedBusinessId = String(body.businessId ?? body.business_id ?? '').trim()
  if (requestedBusinessId && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestedBusinessId)) {
    return json({ error: 'businessId must be a valid UUID' }, 400, corsHeaders)
  }

  let membershipQuery = admin
    .from('staff')
    .select('id,role,business_id')
    .eq('user_id', user.id)
    .eq('active', true)
    .eq('is_active', true)
  if (requestedBusinessId) membershipQuery = membershipQuery.eq('business_id', requestedBusinessId)
  const { data: memberships, error: membershipError } = await membershipQuery.limit(2)

  if (membershipError || memberships?.length !== 1) {
    return json({ error: requestedBusinessId ? 'Not authorized for the requested business' : 'BUSINESS_CONTEXT_REQUIRED' }, 403, corsHeaders)
  }
  const staff = memberships[0]
  if (!staff.business_id || !['owner', 'admin'].includes(staff.role)) {
    return json({ error: 'Only a business owner or admin can reconcile payments' }, 403, corsHeaders)
  }

  const externalReference = String(body.reference || '').trim()
  const requestedPlan = String(body.planCode || '').trim()
  const requestedBilling = body.billingCycle === 'yearly' ? 'yearly' : 'monthly'
  const requestedCurrency = String(body.currency || 'NGN').toUpperCase() === 'USD' ? 'USD' : 'NGN'
  const testReference = String(body.testReference || '').trim()

  if (testReference) {
    const providerResponse = await fetch(
      'https://api.paystack.co/transaction/verify/' + encodeURIComponent(testReference),
      { headers: { Authorization: `Bearer ${secret}` } },
    )
    const providerBody = await providerResponse.json().catch(() => null)
    if (!providerResponse.ok || !providerBody?.status) {
      return json({ error: 'Could not verify the Paystack test reference' }, 502, corsHeaders)
    }
    const p = providerBody.data || {}
    const payerEmail = String(p.customer?.email || '').trim().toLowerCase()
    const staffEmail = String((await admin.auth.admin.getUserById(user.id)).data.user?.email || '').trim().toLowerCase()
    if (payerEmail && staffEmail && payerEmail !== staffEmail) {
      return json({ error: 'Test payment payer email does not match the authenticated Avenize account' }, 403, corsHeaders)
    }
    return json({
      reference: testReference,
      status: String(p.status || 'unknown') === 'success' ? 'success' : 'not_success',
      providerStatus: String(p.status || 'unknown'),
      amount: Number(p.amount || 0),
      requestedAmount: Number(p.requested_amount || 0),
      currency: String(p.currency || ''),
      paidAt: p.paid_at || null,
      channel: p.channel || null,
    }, 200, corsHeaders)
  }

  // External Paystack Shop/payment-link references are accepted only when the
  // authenticated owner/admin binds the exact server-priced Avenize plan. The
  // ledger starts pending and the same atomic settlement RPC handles all writes.
  if (externalReference) {
    if (!requestedPlan || !['starter', 'team', 'business', 'pro', 'scale'].includes(requestedPlan)) {
      return json({ error: 'planCode is required for external reconciliation' }, 400, corsHeaders)
    }

    const { data: basePrice, error: priceError } = await admin.rpc(
      requestedCurrency === 'USD' ? 'plan_price_usd_cents' : 'plan_price_cents',
      { p_plan_code: requestedPlan, p_billing_cycle: requestedBilling },
    )
    if (priceError || !basePrice) return json({ error: 'Could not resolve server-side plan price' }, 500, corsHeaders)

    const expectedAmount = Number(basePrice) + (requestedCurrency === 'NGN' ? Math.round(Number(basePrice) * 0.075) : 0)
    const { data: existing, error: existingError } = await admin
      .from('payment_transactions')
      .select('id,status,business_id')
      .eq('provider', 'paystack')
      .eq('provider_reference', externalReference)
      .maybeSingle()
    if (existingError) return json({ error: 'Could not inspect payment reference' }, 500, corsHeaders)
    if (existing) return json({ error: 'Reference already exists in Avenize ledger', status: existing.status }, 409, corsHeaders)

    const providerResponse = await fetch(
      'https://api.paystack.co/transaction/verify/' + encodeURIComponent(externalReference),
      { headers: { Authorization: `Bearer ${secret}` } },
    )
    const providerBody = await providerResponse.json().catch(() => null)
    if (!providerResponse.ok || !providerBody?.status) {
      return json({ error: 'Could not verify external Paystack reference' }, 502, corsHeaders)
    }

    const p = providerBody.data || {}
    if (String(p.status) !== 'success') {
      return json({ error: 'External Paystack reference is not successful', providerStatus: p.status || 'unknown' }, 409, corsHeaders)
    }

    const amount = Number(p.amount || 0)
    const requestedAmount = Number(p.requested_amount || 0)
    const currency = String(p.currency || '')
    const matches = matchesLedgerWithCustomerFee({
      requestedAmount,
      chargedAmount: amount,
      ledgerAmountCents: expectedAmount,
      providerCurrency: currency,
      ledgerCurrency: requestedCurrency,
    })
    if (!matches) {
      return json({
        error: 'External payment does not exactly match the selected Avenize plan price',
        expectedAmount, requestedAmount, amount, currency,
      }, 409, corsHeaders)
    }

    const payerEmail = String(p.customer?.email || '').trim().toLowerCase()
    const staffEmail = String((await admin.auth.admin.getUserById(user.id)).data.user?.email || '').trim().toLowerCase()
    if (!payerEmail || !staffEmail || payerEmail !== staffEmail) {
      return json({ error: 'External payment payer email must match the authenticated Avenize account' }, 403, corsHeaders)
    }

    const paidAt = String(p.paid_at || new Date().toISOString())
    const { data: inserted, error: insertError } = await admin
      .from('payment_transactions')
      .insert({
        business_id: staff.business_id,
        user_id: user.id,
        provider: 'paystack',
        provider_reference: externalReference,
        kind: 'subscription_checkout',
        plan_code: requestedPlan,
        billing_cycle: requestedBilling,
        amount_cents: expectedAmount,
        currency: requestedCurrency,
        status: 'pending',
        paid_at: null,
        metadata: {
          kind: 'subscription_checkout',
          external_reconciliation: true,
          source: 'paystack_external_payment_link',
          payer_email: payerEmail,
          base_amount_cents: expectedAmount,
        },
      })
      .select('id')
      .single()

    if (insertError || !inserted) return json({ error: 'Could not create Avenize payment ledger entry' }, 500, corsHeaders)

    const { data: settlement, error: settlementError } = await admin.rpc('settle_paystack_payment', {
      p_reference: externalReference,
      p_requested_amount_cents: requestedAmount,
      p_provider_amount_cents: amount,
      p_currency: currency,
      p_paid_at: paidAt,
      p_provider_metadata: {
        channel: p.channel ?? null,
        fees: p.fees ?? null,
        gateway_response: p.gateway_response ?? null,
        payer_email: payerEmail,
      },
      p_source: 'reconciliation',
    })

    if (settlementError || !settlement?.ok) {
      return json({
        error: settlement?.error ?? 'Atomic external payment settlement failed',
        ledgerId: inserted.id,
      }, 500, corsHeaders)
    }

    return json({
      reference: externalReference,
      status: 'success',
      externalReconciliation: true,
      planCode: requestedPlan,
      billingCycle: requestedBilling,
      currency: requestedCurrency,
      amountCents: expectedAmount,
    }, 200, corsHeaders)
  }

  const { data: rows, error } = await admin
    .from('payment_transactions')
    .select('id,provider_reference,status,amount_cents,currency,kind,plan_code,billing_cycle,business_id,metadata')
    .eq('provider', 'paystack')
    .eq('business_id', staff.business_id)
    .eq('status', 'processing')
    .order('created_at', { ascending: false })
    .limit(50)

  if (error) return json({ error: error.message }, 500, corsHeaders)

  const results: unknown[] = []
  for (const tx of rows || []) {
    try {
      const providerResponse = await fetch(
        'https://api.paystack.co/transaction/verify/' + encodeURIComponent(tx.provider_reference),
        { headers: { Authorization: 'Bearer ' + secret } },
      )
      const providerBody = await providerResponse.json().catch(() => null)
      const providerStatus = String(providerBody?.data?.status || 'unknown').toLowerCase()
      const amount = Number(providerBody?.data?.amount || 0)
      const requestedAmount = Number(providerBody?.data?.requested_amount || 0)
      const currency = String(providerBody?.data?.currency || '')
      const matches = matchesLedgerWithCustomerFee({
        requestedAmount,
        chargedAmount: amount,
        ledgerAmountCents: tx.amount_cents,
        providerCurrency: currency,
        ledgerCurrency: tx.currency,
      })

      if (providerStatus === 'success' && matches) {
        const paidAt = String(providerBody?.data?.paid_at || new Date().toISOString())
        const { data: settlement, error: settlementError } = await admin.rpc('settle_paystack_payment', {
          p_reference: tx.provider_reference,
          p_requested_amount_cents: requestedAmount,
          p_provider_amount_cents: amount,
          p_currency: currency,
          p_paid_at: paidAt,
          p_provider_metadata: {
            channel: providerBody?.data?.channel ?? null,
            fees: providerBody?.data?.fees ?? null,
            gateway_response: providerBody?.data?.gateway_response ?? null,
            reconciled: true,
          },
          p_source: 'reconciliation',
        })
        if (settlementError || !settlement?.ok) {
          results.push({ reference: tx.provider_reference, status: 'error', error: settlement?.error ?? settlementError?.message ?? 'settlement failed' })
        } else {
          results.push({ reference: tx.provider_reference, status: settlement.idempotent ? 'already_settled' : 'success', providerStatus })
        }
      } else if (['abandoned', 'failed', 'reversed', 'cancelled'].includes(providerStatus) || !matches) {
        const { error: closeError } = await admin
          .from('payment_transactions')
          .update({
            status: 'failed',
            metadata: {
              ...(tx.metadata || {}),
              reconciled: true,
              provider_status: providerStatus,
              provider_amount: amount || null,
              provider_requested_amount: requestedAmount || null,
            },
            updated_at: new Date().toISOString(),
          })
          .eq('id', tx.id)
          .eq('status', 'processing')
        if (closeError) throw closeError
        results.push({ reference: tx.provider_reference, status: 'failed', providerStatus, amountMatches: matches })
      } else {
        results.push({ reference: tx.provider_reference, status: 'unchanged', providerStatus, amountMatches: matches })
      }
    } catch (error) {
      results.push({ reference: tx.provider_reference, status: 'error', error: error instanceof Error ? error.message : 'unknown' })
    }
  }

  return json({ checked: rows?.length || 0, results }, 200, corsHeaders)
})
