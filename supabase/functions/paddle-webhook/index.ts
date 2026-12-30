import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { parseStrictJsonObjectText, readBoundedRawBody } from '../_shared/strictJsonObject.ts'

const cors = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, paddle-signature',
}
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: cors })

function parseSignature(header: string | null) {
  let timestamp = ''
  const signatures: string[] = []
  for (const piece of String(header || '').split(';')) {
    const [key, ...rest] = piece.split('=')
    if (!key || !rest.length) continue
    const value = rest.join('=').trim()
    if (key.trim() === 'ts') timestamp = value
    if (key.trim() === 'h1') signatures.push(value)
  }
  return { timestamp, signatures }
}

function timingSafeEqualHex(a: string, b: string) {
  if (a.length !== b.length) return false
  let result = 0
  for (let i = 0; i < a.length; i++) result |= a.charCodeAt(i) ^ b.charCodeAt(i)
  return result === 0
}

async function signatureOk(raw: string, header: string | null, secret: string) {
  const { timestamp, signatures } = parseSignature(header)
  if (!timestamp || !signatures.length) return false
  const timestampSeconds = Number(timestamp)
  // Paddle delivery can legitimately be delayed by network/edge retries.
  // Keep replay protection tight enough for a webhook while avoiding false
  // negatives caused by clock skew or queueing.
  if (!Number.isFinite(timestampSeconds) || Math.abs(Date.now() / 1000 - timestampSeconds) > 300) return false
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(`${timestamp}:${raw}`))
  const hex = Array.from(new Uint8Array(digest)).map((x) => x.toString(16).padStart(2, '0')).join('')
  return signatures.some((signature) => timingSafeEqualHex(hex, signature.toLowerCase()))
}

const PLAN_NAMES: Record<string, string> = {
  starter: 'Starter',
  team: 'Team',
  business: 'Business',
  pro: 'Pro',
  scale: 'Scale',
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const secret = Deno.env.get('PADDLE_WEBHOOK_SECRET')
  if (!secret) return json({ error: 'Not configured' }, 503)

  const boundedBody = await readBoundedRawBody(req, 1_048_576)
  if (!boundedBody.ok) return json({ error: boundedBody.error }, boundedBody.status)
  const raw = boundedBody.value
  if (!(await signatureOk(raw, req.headers.get('Paddle-Signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }

  const parsedEvent = parseStrictJsonObjectText(raw, 1_048_576)
  if (!parsedEvent.ok) return json({ error: parsedEvent.error }, parsedEvent.status)
  const event = parsedEvent.value
  const rawEventId = event.event_id ?? event.notification_id
  const eventType = event.event_type
  if (typeof rawEventId !== 'string' || !rawEventId.trim() || rawEventId.length > 200 ||
      typeof eventType !== 'string' || !eventType.trim() || eventType.length > 200) {
    return json({ error: 'Invalid event identity' }, 400)
  }
  if (!event.data || typeof event.data !== 'object' || Array.isArray(event.data)) {
    return json({ error: 'Invalid event data' }, 400)
  }
  const eventId = rawEventId.trim()
  const data = event.data as Record<string, any>
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!)

  const { data: existingEvent, error: existingEventError } = await admin
    .from('payment_webhook_events')
    .select('processing_result, processed_at')
    .eq('provider', 'paddle')
    .eq('event_id', eventId)
    .maybeSingle()
  if (existingEventError) return json({ error: existingEventError.message }, 500)
  if (existingEvent?.processing_result === 'processed') return json({ status: 'duplicate' })

  if (!existingEvent) {
    const { error: ins } = await admin.from('payment_webhook_events').insert({
      provider: 'paddle',
      event_id: eventId,
      event_type: eventType,
      payload: event,
    })
    if (ins?.code !== '23505' && ins) return json({ error: ins.message }, 500)
  }

  const finish = async (result: string, error?: string) => {
    await admin.from('payment_webhook_events')
      .update({ processed_at: new Date().toISOString(), processing_result: result, error: error ?? null })
      .eq('provider', 'paddle').eq('event_id', eventId)
  }

  if (eventType === 'transaction.completed') {
    const transactionId = String(data.id || '')
    const custom = data.custom_data || {}
    const businessId = String(custom.business_id || '')
    const planCode = String(custom.plan_code || '')
    const billingCycle = data.items?.[0]?.price?.billing_cycle?.interval === 'year' ? 'yearly' : 'monthly'
    const expectedPrice = String(custom.paddle_price_id || data.items?.[0]?.price?.id || '')
    const currency = String(data.currency_code || data.details?.totals?.currency_code || '')
    const amountCents = Number(data.details?.totals?.total || 0)
    if (!transactionId || !businessId || !VALID_PLANS.includes(planCode) || currency !== 'USD' || amountCents <= 0) {
      await finish('failed', 'invalid transaction payload')
      return json({ error: 'Invalid transaction payload' }, 400)
    }

    const { data: ledger } = await admin.from('payment_transactions').select('*')
      .eq('provider', 'paddle').eq('provider_reference', transactionId).maybeSingle()
    if (!ledger) {
      await finish('ignored', 'unknown transaction')
      return json({ status: 'ignored' })
    }

    const linePriceId = String(data.items?.[0]?.price?.id || data.details?.line_items?.[0]?.price_id || '')
    if (expectedPrice && linePriceId && expectedPrice !== linePriceId) {
      await finish('failed', 'price mismatch')
      return json({ error: 'Price mismatch' }, 409)
    }

    if (ledger.status === 'success') {
      await finish('processed')
      return json({ status: 'already settled' })
    }

    const occurredAt = event.occurred_at
    const paidAt = typeof occurredAt === 'string' && Number.isFinite(Date.parse(occurredAt))
      ? new Date(occurredAt).toISOString()
      : new Date().toISOString()
    const subscriptionId = data.subscription_id || null
    const nextBilling = data.billing_period?.ends_at || null

    const { error: settle } = await admin.from('payment_transactions').update({
      status: 'success',
      amount_cents: amountCents,
      currency: 'USD',
      verified_at: new Date().toISOString(),
      paid_at: paidAt,
      metadata: { ...(ledger.metadata ?? {}), paddle_transaction_id: transactionId, paddle_subscription_id: subscriptionId, paddle_customer_id: data.customer_id || null },
    }).eq('id', ledger.id)
    if (settle) {
      await finish('failed', settle.message)
      return json({ status: 'failed' }, 500)
    }

    const planName = PLAN_NAMES[planCode] || planCode
    const next = nextBilling ? new Date(nextBilling) : (() => {
      const d = new Date(paidAt)
      billingCycle === 'yearly' ? d.setFullYear(d.getFullYear() + 1) : d.setMonth(d.getMonth() + 1)
      return d
    })()

    const { data: sub, error: subError } = await admin.from('business_subscriptions').upsert({
      business_id: businessId,
      provider: 'paddle',
      provider_customer_code: data.customer_id || null,
      plan_code: planCode,
      plan_name: planName,
      status: 'active',
      billing_cycle: billingCycle,
      amount_cents: amountCents,
      currency: 'USD',
      start_date: paidAt,
      next_billing_date: next.toISOString(),
      cancel_at_period_end: false,
      cancelled_at: null,
      last_payment_reference: transactionId,
      updated_at: new Date().toISOString(),
    }, { onConflict: 'business_id' }).select('id').single()
    if (subError) {
      await finish('failed', subError.message)
      return json({ status: 'failed' }, 500)
    }

    const { data: existingPayment } = await admin.from('subscription_payments')
      .select('id').eq('provider_payment_id', transactionId).maybeSingle()
    if (!existingPayment) {
      const { error: paymentError } = await admin.from('subscription_payments').insert({
        business_id: businessId,
        subscription_id: sub.id,
        provider: 'paddle',
        provider_payment_id: transactionId,
        amount_cents: amountCents,
        currency: 'USD',
        status: 'successful',
        description: `${planName} plan (${billingCycle})`,
        paid_at: paidAt,
      })
      if (paymentError && paymentError.code !== '23505') {
        await finish('failed', paymentError.message)
        return json({ status: 'failed' }, 500)
      }
    }

    const { data: accounting } = await admin.from('payments').select('id')
      .eq('business_id', businessId).eq('reference', transactionId).maybeSingle()
    if (!accounting) {
      const { error: accountingError } = await admin.from('payments').insert({
        business_id: businessId,
        date: paidAt.slice(0, 10),
        amount: amountCents / 100,
        type: 'receive',
        method: 'paddle',
        description: 'Paddle subscription payment',
        reference: transactionId,
        status: 'completed',
        allocation_status: 'unallocated',
        provider: 'paddle',
        currency: 'USD',
        provider_reference: transactionId,
        payment_type: 'subscription_checkout',
        payment_method: 'paddle',
        idempotency_key: `paddle:${transactionId}`,
      })
      if (accountingError && accountingError.code !== '23505') {
        await finish('failed', accountingError.message)
        return json({ status: 'failed' }, 500)
      }
    }

    await finish('processed')
    return json({ status: 'processed' })
  }

  if (eventType === 'subscription.updated' || eventType === 'subscription.canceled' || eventType === 'subscription.activated') {
    const subscriptionId = String(data.id || '')
    const custom = data.custom_data || {}
    const businessId = String(custom.business_id || '')
    if (!subscriptionId || !businessId) {
      await finish('ignored', 'missing subscription mapping')
      return json({ status: 'ignored' })
    }

    const status = data.status === 'canceled' ? 'cancelled' : data.status === 'active' ? 'active' : 'past_due'
    const items = data.items || []
    const price = items[0]?.price
    const interval = price?.billing_cycle?.interval === 'year' ? 'yearly' : 'monthly'
    const planCode = String(custom.plan_code || '')
    if (!VALID_PLANS.includes(planCode)) {
      await finish('ignored', 'unknown plan')
      return json({ status: 'ignored' })
    }

    const { error } = await admin.from('business_subscriptions').update({
      provider: 'paddle',
      provider_customer_code: data.customer_id || null,
      plan_code: planCode,
      plan_name: PLAN_NAMES[planCode] || planCode,
      status,
      billing_cycle: interval,
      next_billing_date: data.next_billed_at || null,
      cancel_at_period_end: Boolean(data.scheduled_change?.action === 'cancel'),
      cancelled_at: status === 'cancelled' ? (data.canceled_at || new Date().toISOString()) : null,
      updated_at: new Date().toISOString(),
    }).eq('business_id', businessId).eq('provider', 'paddle')
    if (error) {
      await finish('failed', error.message)
      return json({ status: 'failed' }, 500)
    }
  }

  await finish('processed')
  return json({ status: 'processed' })
})

const VALID_PLANS = ['starter', 'team', 'business', 'pro', 'scale']
