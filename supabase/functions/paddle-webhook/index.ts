import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { readBoundedRawBody, parseJsonObjectText } from '../_shared/strictJsonObject.ts'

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

  const bounded = await readBoundedRawBody(req, 256 * 1024)
  if (!bounded.ok) return json({ error: bounded.error }, bounded.status)
  const raw = bounded.raw
  if (!(await signatureOk(raw, req.headers.get('Paddle-Signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }

  const parsed = parseJsonObjectText(raw)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status)
  const event = parsed.value
  const eventId = typeof event.event_id === 'string'
    ? event.event_id
    : typeof event.notification_id === 'string' ? event.notification_id : ''
  const eventType = typeof event.event_type === 'string' ? event.event_type : ''
  const dataValue = event.data
  if (!eventId || eventId.length > 200 || !eventType || eventType.length > 120 ||
      !dataValue || typeof dataValue !== 'object' || Array.isArray(dataValue)) {
    return json({ error: 'Invalid event identity or data' }, 400)
  }

  const data = dataValue as Record<string, any>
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

    const paidAt = event.occurred_at || new Date().toISOString()
    const subscriptionId = String(data.subscription_id || '')
    const customerId = String(data.customer_id || '')
    if (!subscriptionId || !customerId) {
      await finish('failed', 'Paddle transaction is missing its subscription or customer identity')
      return json({ status: 'failed' }, 400)
    }
    const { data: settlement, error: settlementError } = await admin.rpc('settle_provider_payment', {
      p_provider: 'paddle',
      p_provider_reference: transactionId,
      p_event_id: eventId,
      p_paid_at: paidAt,
      p_amount_cents: amountCents,
      p_expected_amount_cents: Number(ledger.amount_cents),
      p_currency: currency,
      p_provider_metadata: {
        business_id: ledger.business_id,
        plan_code: ledger.plan_code,
        next_billing_date: data.billing_period?.ends_at || null,
        provider_customer_code: customerId,
        paddle_transaction_id: transactionId,
        paddle_subscription_id: subscriptionId,
        paddle_customer_id: customerId,
        paddle_price_id: expectedPrice || null,
        provider_amount: amountCents,
        provider_currency: currency,
      },
    })
    if (settlementError) {
      await finish('failed', settlementError.message)
      return json({ status: 'failed' }, 500)
    }
    return json({ status: settlement?.status ?? 'processed' })
  }

  if (eventType === 'subscription.updated' || eventType === 'subscription.canceled' || eventType === 'subscription.activated') {
    const subscriptionId = String(data.id || '')
    const custom = data.custom_data || {}
    const businessId = String(custom.business_id || '')
    if (!subscriptionId || !businessId) {
      await finish('ignored', 'missing subscription mapping')
      return json({ status: 'ignored' })
    }

    const customerId = String(data.customer_id || '')
    if (!customerId) {
      await finish('ignored', 'missing Paddle customer identity')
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

    // A signed business_id is not sufficient authority to mutate a subscription.
    // Bind both the lookup and the update to the exact provider subscription and
    // customer stored by the verified transaction settlement.
    const { data: currentSubscription, error: lookupError } = await admin
      .from('business_subscriptions')
      .select('id')
      .eq('business_id', businessId)
      .eq('provider', 'paddle')
      .eq('provider_subscription_id', subscriptionId)
      .eq('provider_customer_code', customerId)
      .maybeSingle()
    if (lookupError) {
      await finish('failed', lookupError.message)
      return json({ status: 'failed' }, 500)
    }
    if (!currentSubscription) {
      await finish('ignored', 'Paddle subscription/customer does not match the canonical business subscription')
      return json({ status: 'ignored' })
    }

    const { data: updatedSubscription, error } = await admin.from('business_subscriptions').update({
      provider: 'paddle',
      provider_customer_code: customerId,
      plan_code: planCode,
      plan_name: PLAN_NAMES[planCode] || planCode,
      status,
      billing_cycle: interval,
      next_billing_date: data.next_billed_at || null,
      cancel_at_period_end: Boolean(data.scheduled_change?.action === 'cancel'),
      cancelled_at: status === 'cancelled' ? (data.canceled_at || new Date().toISOString()) : null,
      updated_at: new Date().toISOString(),
    }).eq('business_id', businessId)
      .eq('provider', 'paddle')
      .eq('provider_subscription_id', subscriptionId)
      .eq('provider_customer_code', customerId)
      .select('id')
      .maybeSingle()
    if (error) {
      await finish('failed', error.message)
      return json({ status: 'failed' }, 500)
    }
    if (!updatedSubscription) {
      await finish('ignored', 'Paddle subscription/customer identity changed before update')
      return json({ status: 'ignored' })
    }
  }

  await finish('processed')
  return json({ status: 'processed' })
})

const VALID_PLANS = ['starter', 'team', 'business', 'pro', 'scale']
