import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const cors = { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Access-Control-Allow-Headers': 'content-type, x-paystack-signature, authorization' }
const PAYSTACK_TIMEOUT_MS = 15_000
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: cors })

async function signatureOk(raw: string, sig: string | null, secret: string) {
  if (!sig) return false
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'])
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(raw))
  const hex = Array.from(new Uint8Array(digest)).map(x => x.toString(16).padStart(2, '0')).join('')
  return hex === sig.toLowerCase()
}

async function verifyPaystack(reference: string, secret: string) {
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), PAYSTACK_TIMEOUT_MS)
  try {
    const response = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, {
      headers: { Authorization: `Bearer ${secret}` },
      signal: controller.signal,
    })
    const body = await response.json().catch(() => null)
    return { response, body }
  } finally { clearTimeout(timeout) }
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !key || !secret) return json({ error: 'Not configured' }, 503)

  const raw = await req.text()
  if (!(await signatureOk(raw, req.headers.get('x-paystack-signature'), secret))) return json({ error: 'Invalid signature' }, 401)

  let event: any
  try { event = JSON.parse(raw) } catch { return json({ error: 'Invalid JSON' }, 400) }
  const eventType = String(event?.event || '')
  if (eventType !== 'charge.success' && eventType !== 'charge.failed') return json({ status: 'ignored' })

  const data = event?.data ?? {}
  const reference = String(data.reference || '').trim()
  if (!reference || reference.length > 128) return json({ error: 'missing reference' }, 400)

  const admin = createClient(url, key)
  const eventId = `${eventType}:${String(data.id ?? reference)}`
  const { error: insertError } = await admin.from('payment_webhook_events').insert({ provider: 'paystack', event_id: eventId, event_type: eventType, payload: event })
  if (insertError?.code === '23505') {
    const { data: existingEvent } = await admin.from('payment_webhook_events').select('processed_at,processing_result').eq('provider', 'paystack').eq('event_id', eventId).maybeSingle()
    if (existingEvent?.processed_at) return json({ status: 'duplicate' })
    // An earlier invocation recorded the event but crashed before settlement.
    // Continue; settle_payment_transaction is idempotent and recoverable.
  } else if (insertError) return json({ error: 'Could not record webhook event' }, 500)

  const finish = async (result: string, error?: string) => {
    await admin.from('payment_webhook_events').update({ processed_at: new Date().toISOString(), processing_result: result, error: error ?? null }).eq('provider', 'paystack').eq('event_id', eventId)
  }

  const { data: rows, error: ledgerError } = await admin.from('payment_transactions').select('id,business_id,status,kind,amount_cents,currency,metadata,paid_at,provider_reference').eq('provider', 'paystack').eq('provider_reference', reference).limit(1)
  if (ledgerError) { await finish('failed', 'ledger lookup failed'); return json({ status: 'failed' }, 500) }
  const ledger = rows?.[0]
  if (!ledger) { await finish('ignored', 'unknown reference'); return json({ status: 'ignored' }) }

  let verified: { response: Response; body: any }
  try { verified = await verifyPaystack(reference, secret) }
  catch (error) {
    await finish('failed', error instanceof Error ? error.message.slice(0, 500) : 'provider unavailable')
    return json({ status: 'failed' }, 502)
  }

  const body = verified.body
  const providerStatus = String(body?.data?.status || '')
  const amount = Number(body?.data?.amount ?? 0)
  const currency = String(body?.data?.currency ?? '')
  const matches = amount === Number(ledger.amount_cents) && currency === String(ledger.currency || 'NGN')

  if (eventType === 'charge.failed') {
    if (ledger.status !== 'success') {
      const { error } = await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...(ledger.metadata ?? {}), paystack_status: providerStatus || 'failed' }, updated_at: new Date().toISOString() }).eq('id', ledger.id).neq('status', 'success')
      if (error) { await finish('failed', error.message); return json({ status: 'failed' }, 500) }
    }
    await finish('processed')
    return json({ status: 'failed' })
  }

  if (!verified.response.ok || body?.status !== true || providerStatus !== 'success') {
    await finish('failed', 'provider verification failed')
    return json({ status: 'failed' }, 409)
  }
  if (!matches) {
    await finish('failed', 'amount or currency mismatch')
    return json({ status: 'failed' }, 409)
  }

  const paidAt = String(body?.data?.paid_at || new Date().toISOString())
  const { data: settled, error: settlementError } = await admin.rpc('settle_payment_transaction', {
    p_ledger_id: ledger.id,
    p_paid_at: paidAt,
    p_metadata: { channel: body?.data?.channel ?? null, provider_amount: amount, provider_currency: currency, verification_source: 'paystack_webhook' },
  })
  if (settlementError || !settled?.ok) {
    await finish('failed', settlementError?.message || 'atomic settlement failed')
    return json({ status: 'failed' }, 500)
  }

  await finish('processed')
  return json({ status: 'processed', reference })
})
