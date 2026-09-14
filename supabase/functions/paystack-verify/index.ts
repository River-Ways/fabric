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
  if (!url || !serviceKey) return json({ error: 'Payment verification unavailable' }, 503)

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
  if (!secret) return json({ error: 'Payment verification unavailable' }, 503)

  const refLimit = await admin.rpc('check_edge_rate_limit', { p_identifier: `reference:${reference}`, p_action: 'paystack_verify_reference', p_max_attempts: VERIFY_REFERENCE_PER_MINUTE, p_window_seconds: 60 })
  const refRow = Array.isArray(refLimit.data) ? refLimit.data[0] : refLimit.data
  if (refLimit.error || !refRow || refRow.allowed !== true) return json({ error: 'Too many verification attempts for this payment' }, 429, { 'Retry-After': String(Math.max(1, Number(refRow?.retry_after || 60))) })

  const { data: ledgerRows, error: ledgerError } = await admin.from('payment_transactions').select('id,business_id,status,kind,plan_code,billing_cycle,amount_cents,currency,paid_at,metadata').eq('provider', 'paystack').eq('provider_reference', reference).limit(1)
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
    const metadata = { ...((ledger.metadata || {}) as Record<string, unknown>), paystack_status: 'success', paystack_channel: p.channel ?? null, verification_source: 'browser_return' }
    if (ledger.status !== 'success') {
      const { data: claimed, error } = await admin.from('payment_transactions').update({ status: 'success', verified_at: new Date().toISOString(), paid_at: paidAt, metadata, updated_at: new Date().toISOString() }).eq('id', ledger.id).eq('status', 'pending').select('id').maybeSingle()
      if (error) return json({ error: 'Could not finalize payment ledger' }, 500)
      if (!claimed) return json({ reference, status: 'success', providerStatus, kind: ledger.kind, planCode: ledger.plan_code, billingCycle: ledger.billing_cycle, amountCents: ledger.amount_cents, currency: ledger.currency, paidAt }, 200)
    } else {
      return json({ reference, status: 'success', providerStatus, kind: ledger.kind, planCode: ledger.plan_code, billingCycle: ledger.billing_cycle, amountCents: ledger.amount_cents, currency: ledger.currency, paidAt: ledger.paid_at }, 200)
    }

    if (ledger.kind === 'subscription' || ledger.kind === 'subscription_checkout') {
      const planName = String((ledger.metadata as Record<string, unknown> | null)?.plan_name || ledger.plan_code || 'Subscription')
      const days = ledger.billing_cycle === 'yearly' ? 365 : 30
      const next = new Date(Date.now() + days * 86400000).toISOString()
      const { data: subscription, error: subError } = await admin.from('business_subscriptions').upsert({ business_id: ledger.business_id, provider: 'paystack', plan_code: ledger.plan_code, plan_name: planName, status: 'active', billing_cycle: ledger.billing_cycle, amount_cents: ledger.amount_cents, currency: ledger.currency, next_billing_date: next, trial_ends_at: null, cancelled_at: null, last_payment_reference: reference }, { onConflict: 'business_id' }).select().single()
      if (subError) return json({ error: 'Could not activate subscription' }, 500)
      const { data: existingPayment } = await admin.from('subscription_payments').select('id').eq('provider_payment_id', reference).maybeSingle()
      if (!existingPayment) {
        const { error } = await admin.from('subscription_payments').insert({ business_id: ledger.business_id, subscription_id: subscription.id, provider: 'paystack', provider_payment_id: reference, amount_cents: ledger.amount_cents, currency: ledger.currency, status: 'successful', description: `${planName} plan (${ledger.billing_cycle})`, paid_at: paidAt })
        if (error && error.code !== '23505') return json({ error: 'Could not record subscription payment' }, 500)
      }
    } else {
      const invoiceId = String((ledger.metadata as Record<string, unknown> | null)?.invoice_id || '')
      if (invoiceId) {
        const { data: invoice } = await admin.from('invoices').select('id,total,amount_paid').eq('id', invoiceId).eq('business_id', ledger.business_id).maybeSingle()
        if (invoice) {
          const paid = Number(invoice.amount_paid || 0) + Number(ledger.amount_cents) / 100
          const balance = Math.max(0, Number(invoice.total) - paid)
          const { error } = await admin.from('invoices').update({ amount_paid: paid, balance, status: balance <= 0.01 ? 'paid' : 'partially_paid', updated_at: new Date().toISOString() }).eq('id', invoiceId).eq('business_id', ledger.business_id)
          if (error) return json({ error: 'Could not update invoice' }, 500)
        }
      }
      const { data: existingAccounting } = await admin.from('payments').select('id').eq('business_id', ledger.business_id).eq('reference', reference).maybeSingle()
      if (!existingAccounting) {
        const { error } = await admin.from('payments').insert({ business_id: ledger.business_id, date: paidAt.slice(0, 10), amount: Number(ledger.amount_cents) / 100, type: 'receive', method: 'paystack', description: 'Paystack customer payment', reference, status: 'completed', allocation_status: 'allocated', invoice_id: invoiceId || null, provider: 'paystack', currency: ledger.currency, provider_reference: reference, payment_type: 'invoice', payment_method: 'paystack', idempotency_key: `paystack:${reference}` })
        if (error && error.code !== '23505') return json({ error: 'Could not record accounting payment' }, 500)
      }
    }
  } else if (['failed', 'abandoned', 'reversed'].includes(providerStatus)) {
    const { error } = await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...((ledger.metadata || {}) as Record<string, unknown>), paystack_status: providerStatus }, updated_at: new Date().toISOString() }).eq('id', ledger.id).eq('status', 'pending')
    if (error) return json({ error: 'Could not update payment status' }, 500)
  }

  return json({ reference, status: providerStatus === 'success' ? 'success' : providerStatus || ledger.status, providerStatus, kind: ledger.kind, planCode: ledger.plan_code, billingCycle: ledger.billing_cycle, amountCents: ledger.amount_cents, currency: ledger.currency, paidAt: providerStatus === 'success' ? p.paid_at : ledger.paid_at })
})
