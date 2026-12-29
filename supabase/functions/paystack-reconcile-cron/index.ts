import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { matchesLedgerWithCustomerFee } from '../_shared/paymentsCore.ts'
const getCorsHeaders = (origin?: string | null) => ({
  'Access-Control-Allow-Origin': origin === 'https://app.avenize.com' || origin === 'https://avenize.com' || origin === 'https://www.avenize.com' ? origin : 'https://app.avenize.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Vary': 'Origin',
})

const json = (body: unknown, status = 200, headers: Record<string,string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, corsHeaders)

  const supplied = req.headers.get('x-cron-secret')
  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Payments are not configured' }, 503, corsHeaders)

  const admin = createClient(url, serviceKey)
  if (!supplied) return json({ error: 'Unauthorized' }, 401, corsHeaders)
  const { data: authorized, error: authzError } = await admin.rpc('paystack_reconcile_cron_authorized', { p_secret: supplied })
  if (authzError || authorized !== true) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const cutoff = new Date(Date.now() - 5 * 60 * 1000).toISOString()
  const { data: rows, error } = await admin
    .from('payment_transactions')
    .select('id,provider_reference,status,amount_cents,currency,kind,plan_code,billing_cycle,business_id,metadata,created_at')
    .eq('provider', 'paystack')
    .eq('status', 'processing')
    .lt('created_at', cutoff)
    .order('created_at', { ascending: true })
    .limit(100)

  if (error) return json({ error: error.message }, 500, corsHeaders)

  const results: unknown[] = []
  for (const tx of rows ?? []) {
    try {
      const res = await fetch(
        'https://api.paystack.co/transaction/verify/' + encodeURIComponent(tx.provider_reference),
        { headers: { Authorization: 'Bearer ' + secret } },
      )
      const body = await res.json().catch(() => null)
      const providerStatus = String(body?.data?.status || 'unknown').toLowerCase()
      const amount = Number(body?.data?.amount || 0)
      const requestedAmount = Number(body?.data?.requested_amount || 0)
      const currency = String(body?.data?.currency || '')
      // "Pass fees to customers" makes data.amount the gross customer charge
      // while data.requested_amount stays the amount Avenize asked for. Compare
      // the ledger against the requested amount and require the gross charge to
      // cover it; comparing against the gross charge would reject every
      // legitimately fee-passed transaction.
      const matches = matchesLedgerWithCustomerFee({
        requestedAmount,
        chargedAmount: amount,
        ledgerAmountCents: tx.amount_cents,
        providerCurrency: currency,
        ledgerCurrency: tx.currency,
      })
      const metadata = {
        ...(tx.metadata || {}),
        reconciled: true,
        paystack_status: providerStatus,
        gateway_response: body?.data?.gateway_response ?? null,
        channel: body?.data?.channel ?? null,
        fees: body?.data?.fees ?? null,
        provider_amount: amount || null,
        provider_requested_amount: requestedAmount || null,
      }

      if (providerStatus === 'success' && matches) {
        const paidAt = body?.data?.paid_at || new Date().toISOString()
        const eventId = 'reconcile-cron:' + tx.provider_reference
        const { error: eventError } = await admin.from('payment_webhook_events').upsert({
          provider: 'paystack', event_id: eventId, event_type: 'reconciliation.cron.completed',
          payload: { reference: tx.provider_reference, status: providerStatus, amount, requestedAmount, currency, paidAt }
        }, { onConflict: 'provider,event_id', ignoreDuplicates: true })
        if (eventError) throw eventError
        const { data: settlement, error: settlementError } = await admin.rpc('settle_provider_payment', {
          p_provider: 'paystack', p_provider_reference: tx.provider_reference, p_event_id: eventId,
          p_paid_at: paidAt, p_amount_cents: amount, p_expected_amount_cents: Number(tx.amount_cents),
          p_currency: currency,
          p_provider_metadata: {
            business_id: tx.business_id, plan_code: tx.plan_code, provider_amount: amount,
            provider_requested_amount: requestedAmount, fees: body?.data?.fees ?? null,
            gateway_response: body?.data?.gateway_response ?? null, channel: body?.data?.channel ?? null,
            reconciled: true, source: 'paystack_reconcile_cron',
          },
        })
        if (settlementError) throw settlementError
        results.push({ reference: tx.provider_reference, status: settlement?.status === 'already_settled' ? 'already_settled' : 'success', providerStatus })
      } else if (['abandoned','failed','reversed','cancelled'].includes(providerStatus) || (providerStatus === 'success' && !matches)) {
        const { error: closeError } = await admin.from('payment_transactions')
          .update({ status:'failed', metadata, updated_at:new Date().toISOString() })
          .eq('id',tx.id).eq('status','processing')
        if (closeError) throw closeError
        results.push({ reference:tx.provider_reference, status:'failed', providerStatus, amountMatches:matches })
      } else {
        results.push({ reference:tx.provider_reference, status:'unchanged', providerStatus, amountMatches:matches })
      }
    } catch (error) {
      results.push({ reference:tx.provider_reference, status:'error', error:error instanceof Error ? error.message : 'unknown' })
    }
  }

  return json({ checked: rows?.length || 0, results }, 200, corsHeaders)
})
