import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { matchesLedgerWithCustomerFee } from '../_shared/paymentsCore.ts'

const getCorsHeaders = (origin?: string | null) => ({
  'Access-Control-Allow-Origin':
    origin === 'https://app.avenize.com' || origin === 'https://avenize.com' || origin === 'https://www.avenize.com'
      ? origin
      : 'https://app.avenize.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-cron-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  Vary: 'Origin',
})

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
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
    .select('id,provider_reference,status,amount_cents,currency,business_id,metadata,created_at')
    .eq('provider', 'paystack')
    .eq('status', 'processing')
    .lt('created_at', cutoff)
    .order('created_at', { ascending: true })
    .limit(100)

  if (error) return json({ error: error.message }, 500, corsHeaders)

  const results: unknown[] = []
  for (const tx of rows ?? []) {
    try {
      const response = await fetch(
        'https://api.paystack.co/transaction/verify/' + encodeURIComponent(tx.provider_reference),
        { headers: { Authorization: 'Bearer ' + secret } },
      )
      const providerBody = await response.json().catch(() => null)
      if (!response.ok || !providerBody?.status) {
        results.push({ reference: tx.provider_reference, status: 'verification_error' })
        continue
      }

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
          results.push({
            reference: tx.provider_reference,
            status: 'error',
            error: settlement?.error ?? settlementError?.message ?? 'settlement failed',
          })
        } else {
          results.push({
            reference: tx.provider_reference,
            status: settlement.idempotent ? 'already_settled' : 'success',
            providerStatus,
          })
        }
      } else if (['abandoned', 'failed', 'reversed', 'cancelled'].includes(providerStatus) || !matches) {
        const { error: closeError } = await admin
          .from('payment_transactions')
          .update({
            status: 'failed',
            metadata: {
              ...(tx.metadata || {}),
              reconciled: true,
              paystack_status: providerStatus,
              provider_amount: amount || null,
              provider_requested_amount: requestedAmount || null,
              provider_currency: currency || null,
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
      results.push({
        reference: tx.provider_reference,
        status: 'error',
        error: error instanceof Error ? error.message : 'unknown',
      })
    }
  }

  return json({ checked: rows?.length || 0, results }, 200, corsHeaders)
})
