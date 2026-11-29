import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { buildVerifiedPaystackSettlementArgs } from '../_shared/paystackSettlement.ts'
import { classifyPaystackVerification } from './verificationState.ts'

const cors = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, x-paystack-signature, authorization',
}
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: cors })

async function signatureOk(raw: string, signature: string | null, secret: string): Promise<boolean> {
  if (!signature) return false
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'],
  )
  const digest = new Uint8Array(
    await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(raw)),
  )
  const provided = signature.trim().toLowerCase()
  if (provided.length !== digest.length * 2) return false
  let difference = 0
  for (let i = 0; i < digest.length; i++) {
    const hi = parseInt(provided.slice(i * 2, i * 2 + 1), 16)
    const lo = parseInt(provided.slice(i * 2 + 1, i * 2 + 2), 16)
    if (Number.isNaN(hi) || Number.isNaN(lo)) return false
    difference |= digest[i] ^ ((hi << 4) | lo)
  }
  return difference === 0
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !key || !secret) return json({ error: 'Payment verification unavailable' }, 503)

  if (Number(req.headers.get('content-length') || 0) > 262144) {
    return json({ error: 'Webhook payload too large' }, 413)
  }
  const raw = await req.text()
  if (raw.length > 262144) return json({ error: 'Webhook payload too large' }, 413)
  if (!(await signatureOk(raw, req.headers.get('x-paystack-signature'), secret))) {
    return json({ error: 'Invalid signature' }, 401)
  }

  let event: Record<string, unknown>
  try {
    event = JSON.parse(raw) as Record<string, unknown>
    if (!event || typeof event !== 'object' || Array.isArray(event)) throw new Error('Not an object')
  } catch {
    return json({ error: 'Invalid webhook JSON' }, 400)
  }
  const eventType = String(event.event || '')
  if (eventType !== 'charge.success' && eventType !== 'charge.failed') {
    return json({ status: 'ignored' })
  }

  const data = (event.data || {}) as Record<string, unknown>
  const reference = typeof data.reference === 'string' ? data.reference : ''
  if (!reference || reference.length > 200) return json({ error: 'Invalid provider reference' }, 400)
  const eventId = eventType + ':' + String(data.id ?? reference)
  if (eventId.length > 250) return json({ error: 'Invalid webhook identifier' }, 400)

  const admin = createClient(url, key)
  const { error: insertError } = await admin.from('payment_webhook_events').insert({
    provider: 'paystack', event_id: eventId, event_type: eventType, payload: event,
  })
  if (insertError?.code === '23505') {
    const { data: existing, error: lookupError } = await admin.from('payment_webhook_events')
      .select('processed_at,processing_result')
      .eq('provider', 'paystack').eq('event_id', eventId).maybeSingle()
    if (lookupError) return json({ error: 'Webhook event lookup unavailable' }, 503)
    if (existing?.processed_at && existing.processing_result === 'processed') {
      return json({ status: 'duplicate' })
    }
  } else if (insertError) {
    return json({ error: 'Webhook event storage unavailable' }, 503)
  }

  const finish = async (result: 'processed' | 'ignored' | 'failed', error?: string) => {
    const { error: updateError } = await admin.from('payment_webhook_events').update({
      processed_at: new Date().toISOString(),
      processing_result: result,
      error: error ?? null,
    }).eq('provider', 'paystack').eq('event_id', eventId)
    if (updateError) throw new Error('Webhook outcome could not be recorded')
  }

  const { data: ledger, error: ledgerError } = await admin.from('payment_transactions')
    .select('id,status,metadata').eq('provider', 'paystack')
    .eq('provider_reference', reference).maybeSingle()
  if (ledgerError) {
    await finish('failed', 'ledger lookup unavailable')
    return json({ error: 'Payment ledger temporarily unavailable' }, 503)
  }
  if (!ledger) {
    await finish('ignored', 'unknown reference')
    return json({ status: 'ignored' })
  }

  let response: Response
  try {
    response = await fetch(
      'https://api.paystack.co/transaction/verify/' + encodeURIComponent(reference),
      { headers: { Authorization: 'Bearer ' + secret }, signal: AbortSignal.timeout(10000) },
    )
  } catch {
    await finish('failed', 'provider verification request unavailable')
    return json({ error: 'Provider verification temporarily unavailable' }, 503)
  }
  if (!response.ok) {
    await finish('failed', 'provider verification HTTP ' + response.status)
    return json({ error: 'Provider verification temporarily unavailable' }, 503)
  }
  const verification = await response.json().catch(() => null)
  if (!verification || verification.status !== true || !verification.data) {
    await finish('failed', 'invalid provider verification response')
    return json({ error: 'Provider verification temporarily unavailable' }, 503)
  }

  const providerData = verification.data as Record<string, unknown>
  if (providerData.reference !== reference) {
    await finish('failed', 'Provider verification reference mismatch')
    return json({ error: 'Paystack verification reference mismatch' }, 409)
  }
  const providerStatus = String(providerData.status ?? '')
  if (classifyPaystackVerification(providerStatus) === 'retry') {
    await finish('failed', 'provider status is not final: ' + providerStatus)
    return json({ error: 'Payment remains unconfirmed; retry verification' }, 503)
  }

  if (providerStatus === 'success') {
    if (eventType !== 'charge.success') {
      await finish('failed', 'charge.failed contradicts provider-verified success')
      return json({ error: 'Conflicting provider event requires reconciliation' }, 409)
    }
    let args
    try {
      args = buildVerifiedPaystackSettlementArgs(reference, providerData, 'webhook')
    } catch (error) {
      await finish('failed', String(error))
      return json({ error: 'Provider reference or amount is invalid' }, 409)
    }
    const { data: settled, error: settlementError } = await admin.rpc(
      'settle_verified_paystack_payment', args,
    )
    if (settlementError || !['settled', 'already_settled'].includes(String(settled?.status))) {
      await finish('failed', settlementError?.message || 'atomic settlement returned no success')
      return json({ error: 'Settlement incomplete; retry or reconcile' }, 503)
    }
    await finish('processed')
    return json({ status: settled.status })
  }

  // Only a terminal, provider-confirmed failure may mark an unsettled row failed.
  if (!['failed', 'abandoned', 'reversed', 'cancelled'].includes(providerStatus)) {
    await finish('failed', 'unrecognized provider status ' + providerStatus)
    return json({ error: 'Unrecognized provider status' }, 503)
  }
  if (eventType !== 'charge.failed') {
    await finish('failed', 'charge.success contradicts provider-confirmed failure')
    return json({ error: 'Conflicting provider event requires reconciliation' }, 409)
  }
  if (ledger.status === 'success') {
    await finish('failed', 'existing successful ledger cannot be downgraded')
    return json({ error: 'Conflicting settled transaction' }, 409)
  }
  const { data: failureRows, error: failureError } = await admin.from('payment_transactions').update({
    status: 'failed',
    metadata: { ...(ledger.metadata || {}), paystack_status: providerStatus },
    updated_at: new Date().toISOString(),
  }).eq('id', ledger.id).in('status', ['pending', 'processing']).select('id')
  if (failureError) {
    await finish('failed', failureError.message)
    return json({ error: 'Could not record provider failure' }, 503)
  }
  if (!failureRows?.length && ledger.status !== 'failed') {
    await finish('failed', 'concurrent settlement prevented terminal-failure update')
    return json({ error: 'Payment state changed; reconcile provider evidence' }, 409)
  }
  await finish('processed')
  return json({ status: 'failed' })
})
