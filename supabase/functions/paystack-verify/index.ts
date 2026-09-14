import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' }
const PAYSTACK_TIMEOUT_MS = 15_000
const VERIFY_REQUESTS_PER_MINUTE = 10
const VERIFY_REFERENCE_PER_MINUTE = 5
const json = (body: unknown, status = 200, extra: Record<string, string> = {}) => new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, ...extra, 'Content-Type': 'application/json' } })

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Payment verification unavailable' }, 503)

  const auth = req.headers.get('Authorization') || ''
  const admin = createClient(url, serviceKey)
  const token = auth.replace(/^Bearer\s+/i, '')
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401)

  const userLimit = await admin.rpc('check_edge_rate_limit', { p_identifier: `user:${user.id}`, p_action: 'paystack_verify', p_max_attempts: VERIFY_REQUESTS_PER_MINUTE, p_window_seconds: 60 })
  const userRow = Array.isArray(userLimit.data) ? userLimit.data[0] : userLimit.data
  if (userLimit.error || !userRow || userRow.allowed !== true) return json({ error: 'Too many payment verification attempts' }, 429, { 'Retry-After': String(Math.max(1, Number(userRow?.retry_after || 60))) })

  const body = await req.json().catch(() => ({}))
  const reference = String(body.reference || '').trim()
  if (!reference || reference.length > 128) return json({ error: 'reference is required' }, 400)

  const refLimit = await admin.rpc('check_edge_rate_limit', { p_identifier: `reference:${reference}`, p_action: 'paystack_verify_reference', p_max_attempts: VERIFY_REFERENCE_PER_MINUTE, p_window_seconds: 60 })
  const refRow = Array.isArray(refLimit.data) ? refLimit.data[0] : refLimit.data
  if (refLimit.error || !refRow || refRow.allowed !== true) return json({ error: 'Too many verification attempts for this payment' }, 429, { 'Retry-After': String(Math.max(1, Number(refRow?.retry_after || 60))) })

  const { data: ledgerRows, error: ledgerError } = await admin.from('payment_transactions').select('id,business_id,status,kind,plan_code,billing_cycle,amount_cents,currency,paid_at,metadata,provider_reference').eq('provider', 'paystack').eq('provider_reference', reference).limit(1)
  if (ledgerError) return json({ error: 'Could not read payment ledger' }, 500)
  const ledger = ledgerRows?.[0]
  if (!ledger) return json({ error: 'Unknown reference' }, 404)

  const { data: membership } = await admin.from('staff').select('id').eq('user_id', user.id).eq('business_id', ledger.business_id).eq('active', true).limit(1)
  if (!membership?.length) return json({ error: 'Not authorized' }, 403)

  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), PAYSTACK_TIMEOUT_MS)
  let verifyRes: Response
  try {
    verifyRes = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, { headers: { Authorization: `Bearer ${secret}` }, signal: controller.signal })
  } catch (error) {
    if (error instanceof DOMException && error.name === 'AbortError') return json({ error: 'Payment provider timed out. Please try again.' }, 504)
    return json({ error: 'Payment provider unavailable. Please try again.' }, 502)
  } finally { clearTimeout(timeout) }

  const verifyBody = await verifyRes.json().catch(() => null)
  if (!verifyRes.ok || !verifyBody?.status) return json({ error: 'Paystack verification failed' }, 502)
  const p = verifyBody.data || {}
  const providerStatus = String(p.status || '')
  const amount = Number(p.amount || 0)
  const currency = String(p.currency || '')
  if (amount !== Number(ledger.amount_cents) || currency !== String(ledger.currency)) return json({ error: 'Payment amount or currency mismatch', reference }, 409)

  if (providerStatus === 'success') {
    const paidAt = String(p.paid_at || new Date().toISOString())
    const { data: settled, error: settlementError } = await admin.rpc('settle_payment_transaction', {
      p_ledger_id: ledger.id,
      p_paid_at: paidAt,
      p_metadata: {
        ...((ledger.metadata || {}) as Record<string, unknown>),
        paystack_status: 'success',
        paystack_channel: p.channel ?? null,
        verification_source: 'browser_return',
      },
    })
    if (settlementError || !settled?.ok) return json({ error: 'Could not finalize payment' }, 500)

    return json({ reference, status: 'success', providerStatus, kind: ledger.kind, planCode: ledger.plan_code, billingCycle: ledger.billing_cycle, amountCents: ledger.amount_cents, currency: ledger.currency, paidAt })
  }

  if (['failed', 'abandoned', 'reversed'].includes(providerStatus)) {
    const { error } = await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...((ledger.metadata || {}) as Record<string, unknown>), paystack_status: providerStatus }, updated_at: new Date().toISOString() }).eq('id', ledger.id).eq('status', 'pending')
    if (error) return json({ error: 'Could not update payment status' }, 500)
  }

  return json({ reference, status: providerStatus || ledger.status, providerStatus, kind: ledger.kind, planCode: ledger.plan_code, billingCycle: ledger.billing_cycle, amountCents: ledger.amount_cents, currency: ledger.currency, paidAt: ledger.paid_at })
})
