import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { classifyRefundOutcome, classifySettlementResult } from '../_shared/paymentsCore.ts'

const cors = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, x-paystack-signature, authorization',
}

const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: cors })

async function signatureOk(raw: string, sig: string | null, secret: string) {
  if (!sig) return false
  const k = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' },
    false,
    ['sign'],
  )
  const d = await crypto.subtle.sign('HMAC', k, new TextEncoder().encode(raw))
  const expected = new Uint8Array(d)
  const provided = String(sig).trim().toLowerCase()
  if (provided.length !== expected.length * 2) return false
  let mismatch = 0
  for (let i = 0; i < expected.length; i++) {
    const hi = parseInt(provided[i * 2], 16)
    const lo = parseInt(provided[i * 2 + 1], 16)
    if (Number.isNaN(hi) || Number.isNaN(lo)) return false
    mismatch |= expected[i] ^ ((hi << 4) | lo)
  }
  return mismatch === 0
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')!
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!secret) return json({ error: 'Not configured' }, 503)

  const raw = await req.text()
  if (!(await signatureOk(raw, req.headers.get('x-paystack-signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }

  let event: any
  try {
    event = JSON.parse(raw)
  } catch {
    return json({ error: 'Invalid JSON' }, 400)
  }

  const eventType = String(event?.event || '')
  const isRefund = eventType === 'refund.processed'
  const isDispute = eventType.startsWith('charge.dispute')
  const isCharge = eventType === 'charge.success' || eventType === 'charge.failed'
  if (!isCharge && !isRefund && !isDispute) return json({ status: 'ignored' })

  const data = event?.data ?? {}
  // Refund and dispute payloads nest the original transaction; the charge
  // payload carries the reference at the top level.
  const reference = String(
    data.reference || data.transaction_reference || data.transaction?.reference || '',
  )
  if (!reference) return json({ error: 'missing reference' }, 400)

  const admin = createClient(url, key)
  const eventId = `${eventType}:${String(data.id ?? data.refund_reference ?? reference)}`

  // Provider-event idempotency, separate from payment idempotency: one row per
  // delivered event, so a retried delivery is recognised even when the payment
  // itself was settled by the other path.
  const { error: ins } = await admin
    .from('payment_webhook_events')
    .insert({ provider: 'paystack', event_id: eventId, event_type: eventType, payload: event })

  if (ins?.code === '23505') {
    const { data: existingEvent, error: existingEventError } = await admin
      .from('payment_webhook_events')
      .select('processed_at,processing_result')
      .eq('provider', 'paystack')
      .eq('event_id', eventId)
      .maybeSingle()
    if (existingEventError) return json({ error: existingEventError.message }, 500)
    if (existingEvent?.processed_at && existingEvent.processing_result === 'processed') {
      return json({ status: 'duplicate' })
    }
  } else if (ins) {
    return json({ error: ins.message }, 500)
  }

  const finish = async (result: string, error?: string) => {
    await admin
      .from('payment_webhook_events')
      .update({ processed_at: new Date().toISOString(), processing_result: result, error: error ?? null })
      .eq('provider', 'paystack')
      .eq('event_id', eventId)
  }

  const { data: rows } = await admin
    .from('payment_transactions')
    .select('*')
    .eq('provider', 'paystack')
    .eq('provider_reference', reference)
    .limit(1)
  const ledger = rows?.[0]
  if (!ledger) {
    await finish('ignored', 'unknown reference')
    return json({ status: 'ignored' })
  }

  // Refunds and reversals are decided by apply_payment_refund, which keeps the
  // original payment intact and only moves its status. They are never modelled
  // by rewriting the charge as failed.
  if (isRefund || isDispute) {
    const refundId = String(data.id ?? data.refund_reference ?? `${eventType}:${reference}`)
    const refundAmount = Number(data.amount ?? data.refund_amount ?? 0)

    const { data: refundData, error: refundError } = await admin.rpc('apply_payment_refund', {
      p_provider: 'paystack',
      p_reference: reference,
      p_refund_id: refundId,
      p_amount_cents: refundAmount > 0 ? Math.round(refundAmount) : Number(ledger.amount_cents),
      p_event_type: eventType,
      p_metadata: {
        paystack_status: data.status ?? null,
        currency: data.currency ?? null,
        dispute_stage: isDispute ? data.status ?? null : null,
        refund_event: eventType,
      },
    })

    if (refundError) {
      await finish('failed', refundError.message)
      return json({ status: 'failed' }, 500)
    }

    const refundOutcome = classifyRefundOutcome(refundData)
    if (refundOutcome === 'unavailable') {
      await finish('failed', 'unrecognised refund response')
      return json({ status: 'failed' }, 500)
    }

    await finish('processed')
    return json({ status: refundOutcome })
  }

  const verify = await fetch(
    `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
    { headers: { Authorization: `Bearer ${secret}` } },
  )
  const body = await verify.json().catch(() => null)
  const verified = body?.status === true && body?.data?.status === 'success'
  const amount = Number(body?.data?.amount ?? 0)
  const requestedAmount = Number(body?.data?.requested_amount ?? 0)
  const currency = String(body?.data?.currency ?? '')
  const matches =
    requestedAmount === Number(ledger.amount_cents) &&
    amount >= requestedAmount &&
    currency === String(ledger.currency || 'NGN')

  if (eventType === 'charge.failed') {
    await admin
      .from('payment_transactions')
      .update({
        status: 'failed',
        metadata: {
          ...(ledger.metadata ?? {}),
          paystack_status: String(data.status || 'failed'),
          gateway_response: data.gateway_response ?? null,
          channel: data.channel ?? null,
          fees: data.fees ?? null,
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
      .neq('status', 'success')
    await finish('processed')
    return json({ status: 'failed' })
  }

  if (!verified || !matches) {
    await admin
      .from('payment_transactions')
      .update({
        status: ledger.status === 'success' ? 'success' : 'failed',
        metadata: {
          ...(ledger.metadata ?? {}),
          verify_status: body?.data?.status ?? 'unverified',
          paystack_status: body?.data?.status ?? 'unverified',
          verify_amount: amount || null,
          verify_currency: currency || null,
          gateway_response: body?.data?.gateway_response ?? null,
          channel: body?.data?.channel ?? null,
          fees: body?.data?.fees ?? null,
        },
        updated_at: new Date().toISOString(),
      })
      .eq('id', ledger.id)
    await finish('failed', !verified ? 'verification failed' : 'amount or currency mismatch')
    return json({ status: 'failed' }, 409)
  }

  const paidAt = body?.data?.paid_at || new Date().toISOString()

  // ONE transaction: ledger + subscription + entitlement (via the sync trigger)
  // commit together or not at all. The webhook and the browser return can race;
  // settle_payment locks the ledger row so exactly one settles and the other is
  // told already_settled.
  const { data: settlementData, error: settlementError } = await admin.rpc('settle_payment', {
    p_provider: 'paystack',
    p_reference: reference,
    p_paid_at: paidAt,
    p_provider_metadata: {
      channel: body?.data?.channel ?? null,
      provider_amount: amount,
      provider_currency: currency,
      paystack_status: 'success',
      gateway_response: body?.data?.gateway_response ?? null,
      fees: body?.data?.fees ?? null,
      verification_source: 'webhook',
    },
  })

  if (settlementError) {
    await finish('failed', settlementError.message)
    return json({ status: 'failed' }, 500)
  }

  // A refund delivered before settlement is reconciled by the database trigger.
  // Read the committed state before invoice accounting; a fully refunded payment
  // must never be recorded as a completed invoice payment.
  const { data: finalLedger, error: finalLedgerError } = await admin
    .from('payment_transactions')
    .select('status')
    .eq('id', ledger.id)
    .maybeSingle()
  if (finalLedgerError) {
    await finish('failed', finalLedgerError.message)
    return json({ status: 'failed' }, 500)
  }
  if (finalLedger?.status === 'refunded') {
    await finish('processed')
    return json({ status: finalLedger.status })
  }

  const outcome = classifySettlementResult(settlementData)
  if (outcome === 'unavailable' || outcome === 'rejected' || outcome === 'unknown_reference') {
    await finish('failed', outcome)
    return json({ status: 'failed' }, 500)
  }

  // Invoice and accounting settlement stay outside the transaction (F-04b) and
  // run only on the call that actually settled the ledger, never on a replay.
  if (outcome === 'deferred_invoice') {
    const invoiceId = String((ledger.metadata ?? {}).invoice_id ?? '')
    if (invoiceId) {
      const { data: inv } = await admin
        .from('invoices')
        .select('id,total,amount_paid')
        .eq('id', invoiceId)
        .eq('business_id', ledger.business_id)
        .maybeSingle()
      if (inv) {
        const paid = Number(inv.amount_paid || 0) + Number(ledger.amount_cents) / 100
        const balance = Math.max(0, Number(inv.total) - paid)
        const { error: e } = await admin
          .from('invoices')
          .update({
            amount_paid: paid,
            balance,
            status: balance <= 0.01 ? 'paid' : 'partially_paid',
            updated_at: new Date().toISOString(),
          })
          .eq('id', invoiceId)
          .eq('business_id', ledger.business_id)
        if (e) {
          await finish('failed', e.message)
          return json({ status: 'failed' }, 500)
        }
      }
    }

    const { data: accounting } = await admin
      .from('payments')
      .select('id')
      .eq('business_id', ledger.business_id)
      .eq('reference', reference)
      .maybeSingle()
    if (!accounting) {
      const { error: e } = await admin.from('payments').insert({
        business_id: ledger.business_id,
        date: paidAt.slice(0, 10),
        amount: Number(ledger.amount_cents) / 100,
        type: 'receive',
        method: 'paystack',
        description: ledger.kind === 'invoice' ? 'Paystack invoice payment' : 'Paystack payment',
        reference,
        status: 'completed',
        allocation_status: 'unallocated',
        invoice_id: invoiceId || null,
        provider: 'paystack',
        currency: ledger.currency,
        provider_reference: reference,
        payment_type: ledger.kind,
        payment_method: 'paystack',
        idempotency_key: `paystack:${reference}`,
      })
      if (e && e.code !== '23505') {
        await finish('failed', e.message)
        return json({ status: 'failed' })
      }
    }
  }

  await finish('processed')
  return json({ status: outcome })
})
