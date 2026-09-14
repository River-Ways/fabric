import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const MAX_WEBHOOK_BYTES = 256 * 1024

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
})

function timingSafeHexEqual(expected: string, received: string): boolean {
  const a = expected.trim().toLowerCase()
  const b = received.trim().toLowerCase()
  if (!/^[0-9a-f]{128}$/.test(a) || !/^[0-9a-f]{128}$/.test(b) || a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return diff === 0
}

async function signatureOk(raw: string, signature: string | null, secret: string): Promise<boolean> {
  if (!signature) return false
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'])
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(raw))
  const expected = Array.from(new Uint8Array(digest)).map((value) => value.toString(16).padStart(2, '0')).join('')
  return timingSafeHexEqual(expected, signature)
}

serve(async (req) => {
  // Paystack webhooks are server-to-server. Do not expose browser CORS.
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const contentLength = Number(req.headers.get('content-length') || 0)
  if (Number.isFinite(contentLength) && contentLength > MAX_WEBHOOK_BYTES) return json({ error: 'Payload too large' }, 413)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Not configured' }, 503)

  const raw = await req.text()
  if (new TextEncoder().encode(raw).byteLength > MAX_WEBHOOK_BYTES) return json({ error: 'Payload too large' }, 413)
  if (!(await signatureOk(raw, req.headers.get('x-paystack-signature'), secret))) return json({ error: 'Invalid signature' }, 401)

  let event: any
  try {
    event = JSON.parse(raw)
  } catch {
    return json({ error: 'Invalid JSON' }, 400)
  }

  const eventType = String(event?.event || '')
  if (eventType !== 'charge.success' && eventType !== 'charge.failed') return json({ status: 'ignored' })

  const data = event?.data ?? {}
  const reference = String(data.reference || '').trim()
  const providerEventId = String(data.id || '').trim()
  if (!reference || reference.length > 128 || !providerEventId || providerEventId.length > 128) return json({ error: 'Invalid webhook event' }, 400)

  const admin = createClient(url, serviceKey)
  // Paystack event IDs are the durable replay/idempotency key; do not fall back to payment reference.
  const eventId = `paystack:${providerEventId}`
  const { error: insertError } = await admin.from('payment_webhook_events').insert({ provider: 'paystack', event_id: eventId, event_type: eventType, payload: event })
  if (insertError?.code === '23505') return json({ status: 'duplicate' })
  if (insertError) return json({ error: 'Webhook event could not be recorded' }, 500)

  const finish = async (result: string, error?: string) => {
    await admin.from('payment_webhook_events').update({ processed_at: new Date().toISOString(), processing_result: result, error: error ?? null }).eq('provider', 'paystack').eq('event_id', eventId)
  }

  const { data: rows, error: ledgerLookupError } = await admin
    .from('payment_transactions')
    .select('*')
    .eq('provider', 'paystack')
    .eq('provider_reference', reference)
    .limit(1)
  if (ledgerLookupError) {
    await finish('failed', 'ledger lookup failed')
    return json({ error: 'Payment lookup failed' }, 500)
  }

  const ledger = rows?.[0]
  if (!ledger) {
    await finish('ignored', 'unknown reference')
    return json({ status: 'ignored' })
  }

  if (eventType === 'charge.failed') {
    if (ledger.status !== 'success') {
      await admin.from('payment_transactions').update({ status: 'failed', updated_at: new Date().toISOString() }).eq('id', ledger.id).eq('status', 'pending')
    }
    await finish('processed')
    return json({ status: 'failed' })
  }

  const verify = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, {
    headers: { Authorization: `Bearer ${secret}` },
    signal: AbortSignal.timeout(10_000),
  })
  const verifiedBody = await verify.json().catch(() => null)
  const verified = verify.ok && verifiedBody?.status === true && verifiedBody?.data?.status === 'success'
  const providerAmount = Number(verifiedBody?.data?.amount ?? 0)
  const providerCurrency = String(verifiedBody?.data?.currency ?? '').toUpperCase()
  const ledgerAmount = Number(ledger.amount_cents)
  const ledgerCurrency = String(ledger.currency || 'NGN').toUpperCase()
  const matches = Number.isSafeInteger(providerAmount) && providerAmount === ledgerAmount && providerCurrency === ledgerCurrency

  if (!verified || !matches) {
    await admin.from('payment_transactions').update({
      status: ledger.status === 'success' ? 'success' : 'failed',
      metadata: { ...(ledger.metadata ?? {}), verify_status: verifiedBody?.data?.status ?? 'unverified', verify_amount: providerAmount || null, verify_currency: providerCurrency || null },
      updated_at: new Date().toISOString(),
    }).eq('id', ledger.id)
    await finish('failed', !verified ? 'verification failed' : 'amount or currency mismatch')
    return json({ status: 'failed' }, 409)
  }

  if (ledger.status === 'success') {
    await finish('processed')
    return json({ status: 'already settled' })
  }

  const paidAt = verifiedBody?.data?.paid_at || new Date().toISOString()
  const { error: settleError } = await admin.from('payment_transactions').update({
    status: 'success',
    verified_at: new Date().toISOString(),
    paid_at: paidAt,
    metadata: { ...(ledger.metadata ?? {}), channel: verifiedBody?.data?.channel ?? null, provider_amount: providerAmount, provider_currency: providerCurrency },
  }).eq('id', ledger.id).eq('status', 'pending')
  if (settleError) {
    await finish('failed', 'ledger settlement failed')
    return json({ status: 'failed' }, 500)
  }

  if (ledger.kind === 'subscription' || ledger.kind === 'subscription_checkout') {
    const plan = ledger.plan_code || 'starter'
    const cycle = ledger.billing_cycle === 'yearly' ? 'yearly' : 'monthly'
    const names: Record<string, string> = { starter: 'Starter', team: 'Team', business: 'Business', pro: 'Pro', scale: 'Scale' }
    const next = new Date(paidAt)
    if (cycle === 'yearly') next.setFullYear(next.getFullYear() + 1)
    else next.setMonth(next.getMonth() + 1)
    const { data: sub, error: subscriptionError } = await admin.from('business_subscriptions').upsert({
      business_id: ledger.business_id,
      provider: 'paystack',
      plan_code: plan,
      plan_name: names[plan] ?? plan,
      status: 'active',
      billing_cycle: cycle,
      amount_cents: ledger.amount_cents,
      currency: ledger.currency,
      start_date: paidAt,
      next_billing_date: next.toISOString(),
      cancel_at_period_end: false,
      cancelled_at: null,
      last_payment_reference: reference,
      updated_at: new Date().toISOString(),
    }, { onConflict: 'business_id' }).select('id').single()
    if (subscriptionError) {
      await finish('failed', 'subscription activation failed')
      return json({ status: 'failed' }, 500)
    }

    const { data: existing } = await admin.from('subscription_payments').select('id').eq('provider_payment_id', reference).maybeSingle()
    if (!existing) {
      const { error } = await admin.from('subscription_payments').insert({ business_id: ledger.business_id, subscription_id: sub.id, provider: 'paystack', provider_payment_id: reference, amount_cents: ledger.amount_cents, currency: ledger.currency, status: 'successful', description: `${names[plan] ?? plan} plan (${cycle})`, paid_at: paidAt })
      if (error && error.code !== '23505') {
        await finish('failed', 'subscription payment record failed')
        return json({ status: 'failed' }, 500)
      }
    }
  } else {
    const invoiceId = String((ledger.metadata ?? {}).invoice_id ?? '')
    if (invoiceId) {
      const { data: invoice } = await admin.from('invoices').select('id,total,amount_paid').eq('id', invoiceId).eq('business_id', ledger.business_id).maybeSingle()
      if (invoice) {
        const paid = Number(invoice.amount_paid || 0) + Number(ledger.amount_cents) / 100
        const balance = Math.max(0, Number(invoice.total) - paid)
        const { error } = await admin.from('invoices').update({ amount_paid: paid, balance, status: balance <= 0.01 ? 'paid' : 'partially_paid', updated_at: new Date().toISOString() }).eq('id', invoiceId).eq('business_id', ledger.business_id)
        if (error) {
          await finish('failed', 'invoice settlement failed')
          return json({ status: 'failed' }, 500)
        }
      }
    }
  }

  const { data: accounting } = await admin.from('payments').select('id').eq('business_id', ledger.business_id).eq('reference', reference).maybeSingle()
  if (!accounting) {
    const { error } = await admin.from('payments').insert({
      business_id: ledger.business_id,
      date: paidAt.slice(0, 10),
      amount: Number(ledger.amount_cents) / 100,
      type: 'receive',
      method: 'paystack',
      description: ledger.kind === 'invoice' ? 'Paystack invoice payment' : 'Paystack payment',
      reference,
      status: 'completed',
      allocation_status: 'unallocated',
      invoice_id: String((ledger.metadata ?? {}).invoice_id ?? '') || null,
      provider: 'paystack',
      currency: ledger.currency,
      provider_reference: reference,
      payment_type: ledger.kind,
      payment_method: 'paystack',
      idempotency_key: `paystack:${reference}`,
    })
    if (error && error.code !== '23505') {
      await finish('failed', 'accounting payment record failed')
      return json({ status: 'failed' })
    }
  }

  await finish('processed')
  return json({ status: 'processed' })
})
