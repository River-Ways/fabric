import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import {
  classifyPaystackEvent,
  matchesLedgerWithCustomerFee,
  verifyPaystackSignature,
  webhookEventId,
} from '../_shared/paymentsCore.ts'

const cors = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, x-paystack-signature, authorization',
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: cors })

async function fetchWithTimeout(input: RequestInfo | URL, init: RequestInit = {}, timeoutMs = 10000) {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    return await fetch(input, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
  }
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Payment settlement unavailable' }, 503)

  const raw = await req.text()
  if (!(await verifyPaystackSignature(raw, req.headers.get('x-paystack-signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }

  let event: Record<string, unknown>
  try {
    event = JSON.parse(raw) as Record<string, unknown>
  } catch {
    return json({ error: 'Invalid JSON' }, 400)
  }

  const eventType = String(event.event ?? '')
  const eventClass = classifyPaystackEvent(eventType)
  if (eventClass === 'ignored') return json({ status: 'ignored' })

  const data = (event.data && typeof event.data === 'object' ? event.data : {}) as Record<string, unknown>
  const reference = typeof data.reference === 'string' ? data.reference.trim() : ''
  if (!reference) return json({ error: 'missing reference' }, 400)

  const admin = createClient(url, serviceKey)
  const eventId = webhookEventId(eventType, data)
  const { error: insertError } = await admin.from('payment_webhook_events').insert({
    provider: 'paystack',
    event_id: eventId,
    event_type: eventType,
    payload: event,
  })

  if (insertError?.code === '23505') {
    const { data: existingEvent, error: lookupError } = await admin
      .from('payment_webhook_events')
      .select('processed_at,processing_result')
      .eq('provider', 'paystack')
      .eq('event_id', eventId)
      .maybeSingle()

    if (lookupError) return json({ error: 'Could not inspect webhook idempotency record' }, 500)
    if (existingEvent?.processed_at && existingEvent.processing_result === 'processed') {
      return json({ status: 'duplicate' })
    }
  } else if (insertError) {
    return json({ error: 'Could not persist webhook event' }, 500)
  }

  const finish = async (result: 'processed' | 'duplicate' | 'ignored' | 'failed', error?: string) => {
    const { error: updateError } = await admin
      .from('payment_webhook_events')
      .update({
        processed_at: new Date().toISOString(),
        processing_result: result,
        error: error ?? null,
      })
      .eq('provider', 'paystack')
      .eq('event_id', eventId)
    return updateError
  }

  const { data: ledger, error: ledgerError } = await admin
    .from('payment_transactions')
    .select('id,business_id,provider_reference,amount_cents,currency,status,kind,plan_code,billing_cycle,metadata,settlement_state')
    .eq('provider', 'paystack')
    .eq('provider_reference', reference)
    .maybeSingle()

  if (ledgerError) {
    await finish('failed', 'ledger lookup failed')
    return json({ error: 'Could not read payment ledger' }, 500)
  }
  if (!ledger) {
    await finish('ignored', 'unknown reference')
    return json({ status: 'ignored' })
  }

  if (eventClass === 'charge_failed') {
    const { error: failError } = await admin
      .from('payment_transactions')
      .update({
        status: 'failed',
        metadata: {
          ...((ledger.metadata ?? {}) as Record<string, unknown>),
          paystack_status: String(data.status ?? 'failed'),
          gateway_response: data.gateway_response ?? null,
          channel: data.channel ?? null,
          fees: data.fees ?? null,
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
      .in('status', ['pending', 'processing'])

    if (failError) {
      await finish('failed', failError.message)
      return json({ error: 'Could not record failed payment event' }, 500)
    }
    const finishError = await finish('processed')
    if (finishError) return json({ error: 'Could not finalize webhook event' }, 500)
    return json({ status: 'failed' })
  }

  let verifyResponse: Response
  try {
    verifyResponse = await fetchWithTimeout(
      `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
      { headers: { Authorization: `Bearer ${secret}` } },
    )
  } catch {
    await finish('failed', 'Paystack verification timed out')
    return json({ error: 'Paystack verification timed out' }, 504)
  }

  const verifyBody = await verifyResponse.json().catch(() => null)
  if (!verifyResponse.ok || verifyBody?.status !== true) {
    await finish('failed', 'Paystack verification failed')
    return json({ error: 'Paystack verification failed' }, 502)
  }

  const providerData = (verifyBody.data ?? {}) as Record<string, unknown>
  if (String(providerData.status ?? '') !== 'success') {
    await finish('failed', 'provider transaction is not successful')
    return json({ error: 'Provider transaction is not successful' }, 409)
  }

  const requestedAmount = Number(providerData.requested_amount ?? 0)
  const providerAmount = Number(providerData.amount ?? 0)
  const currency = String(providerData.currency ?? '')
  const matches = matchesLedgerWithCustomerFee({
    requestedAmount,
    chargedAmount: providerAmount,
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
          ...((ledger.metadata ?? {}) as Record<string, unknown>),
          settlement_error: 'amount_or_currency_mismatch',
          provider_requested_amount: requestedAmount,
          provider_amount: providerAmount,
          provider_currency: currency,
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
      .in('status', ['pending', 'processing'])

    await finish('failed', 'amount or currency mismatch')
    if (mismatchError) return json({ error: 'Could not persist payment mismatch' }, 500)
    return json({ status: 'failed' }, 409)
  }

  const paidAt = String(providerData.paid_at || new Date().toISOString())
  const { data: settlement, error: settlementError } = await admin.rpc('settle_paystack_payment', {
    p_reference: reference,
    p_requested_amount_cents: requestedAmount,
    p_provider_amount_cents: providerAmount,
    p_currency: currency,
    p_paid_at: paidAt,
    p_provider_metadata: {
      channel: providerData.channel ?? null,
      fees: providerData.fees ?? null,
      gateway_response: providerData.gateway_response ?? null,
    },
    p_source: 'webhook',
  })

  if (settlementError) {
    await finish('failed', settlementError.message)
    return json({ error: 'Atomic payment settlement failed' }, 500)
  }
  if (!settlement?.ok) {
    await finish('failed', String(settlement?.error ?? 'settlement rejected'))
    return json({ error: settlement?.error ?? 'Settlement rejected' }, 409)
  }

  const finishError = await finish(settlement.idempotent ? 'duplicate' : 'processed')
  if (finishError) return json({ error: 'Payment settled but webhook event finalization failed' }, 500)

  return json({ status: settlement.idempotent ? 'duplicate' : 'processed' })
})
