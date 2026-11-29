import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { buildPaddleSettlementArgs } from '../_shared/paddleSettlement.ts'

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
  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!secret || !supabaseUrl || !serviceKey) return json({ error: 'Webhook unavailable' }, 503)
  const paddleMode = String(Deno.env.get('PADDLE_ENVIRONMENT') || 'sandbox').toLowerCase()
  const appUrl = (Deno.env.get('APP_URL') || 'https://app.avenize.com').replace(/\/$/, '')
  if (appUrl === 'https://app.avenize.com' && paddleMode !== 'production') {
    return json({ error: 'Live USD settlement is not configured' }, 503)
  }

  if (Number(req.headers.get('content-length') || 0) > 262144) return json({ error: 'Payload too large' }, 413)
  const raw = await req.text()
  if (new TextEncoder().encode(raw).length > 262144) return json({ error: 'Payload too large' }, 413)
  if (!(await signatureOk(raw, req.headers.get('Paddle-Signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }
  let event: Record<string, any>
  try {
    event = JSON.parse(raw)
    if (!event || typeof event !== 'object' || Array.isArray(event)) throw new Error('Invalid object')
  } catch {
    return json({ error: 'Invalid JSON' }, 400)
  }
  const eventType = String(event.event_type ?? '')
  const eventId = String(event.event_id ?? event.notification_id ?? '')
  if (!eventId || eventId.length > 200 || !eventType) return json({ error: 'Missing event identity' }, 400)
  if (!['transaction.completed', 'subscription.updated', 'subscription.canceled', 'subscription.activated'].includes(eventType)) {
    return json({ status: 'ignored' })
  }

  const admin = createClient(supabaseUrl, serviceKey)
  const { error: creationError } = await admin.from('payment_webhook_events').insert({
    provider: 'paddle', event_id: eventId, event_type: eventType, payload: event,
  })
  if (creationError && creationError.code !== '23505') {
    return json({ error: 'Could not persist webhook event' }, 503)
  }
  if (creationError?.code === '23505') {
    const { data: prior, error: priorError } = await admin.from('payment_webhook_events')
      .select('processed_at,processing_result').eq('provider', 'paddle')
      .eq('event_id', eventId).maybeSingle()
    if (priorError) return json({ error: 'Webhook state unavailable' }, 503)
    if (prior?.processed_at && prior.processing_result === 'processed') return json({ status: 'duplicate' })
  }
  const finish = async (result: 'processed' | 'ignored' | 'failed', error: string | null = null) => {
    const { error: persistError } = await admin.from('payment_webhook_events')
      .update({ processed_at: new Date().toISOString(), processing_result: result, error })
      .eq('provider', 'paddle').eq('event_id', eventId)
    if (persistError) throw new Error('Could not persist Paddle webhook outcome')
  }

  const data = event.data && typeof event.data === 'object' ? event.data : {}
  if (eventType === 'transaction.completed') {
    const transactionId = String(data.id ?? '')
    if (!transactionId || transactionId.length > 200 || data.status !== 'completed') {
      await finish('failed', 'Transaction was not provider-completed')
      return json({ error: 'Paddle completion evidence invalid' }, 409)
    }
    const { data: ledger, error: ledgerError } = await admin.from('payment_transactions')
      .select('id,business_id,status,kind,plan_code,billing_cycle,currency,metadata')
      .eq('provider','paddle').eq('provider_reference',transactionId).maybeSingle()
    if (ledgerError) {
      await finish('failed', 'Ledger lookup unavailable')
      return json({ error: 'Ledger lookup unavailable' }, 503)
    }
    if (!ledger) {
      await finish('ignored', 'Unknown Paddle reference; manual investigation required')
      return json({ status: 'ignored' })
    }
    const args = buildPaddleSettlementArgs(
      data as Record<string, unknown>,
      ledger as Record<string, unknown>,
      transactionId,
      event.occurred_at,
    )
    if (!args) {
      await finish('failed', 'Signed Paddle completion does not match checkout ledger and price')
      return json({ error: 'Paddle transaction requires reconciliation' }, 409)
    }
    const { data: result, error: settlementError } = await admin.rpc(
      'settle_verified_paddle_subscription', args,
    )
    if (settlementError || !['settled', 'already_settled'].includes(String(result?.status))) {
      await finish('failed', 'Atomic Paddle settlement unavailable or rejected')
      return json({ error: 'Paddle settlement incomplete; retry or reconcile' }, 503)
    }
    await finish('processed')
    return json({ status: result.status })
  }

  // Lifecycle events MUST target an already-bound Paddle subscription.
  // Signed custom_data alone cannot transfer ownership or change a plan.
  const subId = String(data.id ?? '')
  const customBusiness = String(data.custom_data?.business_id ?? '')
  if (!subId || !customBusiness || subId.length > 200) {
    await finish('ignored', 'Unmapped Paddle subscription lifecycle event')
    return json({ status: 'ignored' })
  }
  const validStatus = ['active', 'canceled', 'past_due', 'paused']
  if (!validStatus.includes(String(data.status || ''))) {
    await finish('ignored', 'Unsupported Paddle subscription lifecycle status')
    return json({ status: 'ignored' })
  }
  const status = data.status === 'canceled' ? 'cancelled' : String(data.status)
  const occurredAt = typeof event.occurred_at === 'string' &&
    Number.isFinite(Date.parse(event.occurred_at)) ? event.occurred_at : null
  if (!occurredAt) {
    await finish('failed', 'Signed lifecycle event has no valid occurrence timestamp')
    return json({ error: 'Paddle event timestamp invalid' }, 400)
  }
  const nextBilling = typeof data.next_billed_at === 'string' &&
    Number.isFinite(Date.parse(data.next_billed_at)) ? data.next_billed_at : null
  const cancelledAt = typeof data.canceled_at === 'string' &&
    Number.isFinite(Date.parse(data.canceled_at)) ? data.canceled_at : null
  const { data: applied, error: updateError } = await admin.rpc(
    'apply_verified_paddle_lifecycle', {
      p_business_id: customBusiness,
      p_subscription_id: subId,
      p_status: status,
      p_cancel_at_period_end: data.scheduled_change?.action === 'cancel',
      p_cancelled_at: cancelledAt,
      p_next_billing_at: nextBilling,
      p_occurred_at: occurredAt,
    },
  )
  if (updateError || !['updated','ignored'].includes(String(applied?.status))) {
    await finish('failed', 'Serialized lifecycle update unavailable')
    return json({ error: 'Paddle lifecycle temporarily unavailable' }, 503)
  }
  if (applied.status === 'ignored') {
    await finish('ignored', 'Unmapped or older provider subscription event')
    return json({ status: 'ignored' })
  }
  await finish('processed')
  return json({ status: 'processed' })
})
