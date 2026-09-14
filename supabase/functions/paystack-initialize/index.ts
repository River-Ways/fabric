import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const json = (body: unknown, status = 200, req?: Request) => {
  const headers = req ? getCorsHeaders(req) : getCorsHeaders(new Request('https://app.avenize.com'))
  return new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })
}

Deno.serve(async (req) => {
  const cors = getCorsHeaders(req)
  if (!isAllowedOrigin(req)) return json({ error: 'Origin not allowed' }, 403, req)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, req)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const secret = Deno.env.get('PAYSTACK_SECRET_KEY')
  if (!url || !serviceKey || !secret) return json({ error: 'Payment initialization unavailable' }, 503, req)

  const auth = req.headers.get('Authorization') || ''
  const token = auth.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, req)
  const admin = createClient(url, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, req)

  try {
    const body = await req.json()
    const invoiceId = typeof body.invoice_id === 'string' ? body.invoice_id.trim() : ''
    let businessId = typeof body.business_id === 'string' ? body.business_id.trim() : ''
    let email = typeof body.email === 'string' ? body.email.trim().slice(0, 320) : ''
    let currency = typeof body.currency === 'string' ? body.currency.trim().toUpperCase() : 'NGN'
    let amountKobo = 0
    let planCode: string | null = null
    let billingCycle: string | null = null
    let planName: string | null = null
    const kind = invoiceId ? 'invoice' : 'subscription'

    if (invoiceId) {
      const { data: invoice, error } = await admin.from('invoices').select('id,business_id,total,currency,client_email,status').eq('id', invoiceId).single()
      if (error || !invoice) return json({ error: 'Invoice not found' }, 404, req)
      if (invoice.status === 'paid') return json({ error: 'Invoice already paid' }, 409, req)
      businessId = invoice.business_id
      email = invoice.client_email || user.email || ''
      currency = invoice.currency || currency
      amountKobo = Math.round(Number(invoice.total) * 100)
      if (!Number.isFinite(amountKobo) || amountKobo <= 0) return json({ error: 'Invoice amount is invalid' }, 400, req)
    } else {
      planCode = typeof body.plan_code === 'string' ? body.plan_code.trim().toLowerCase() : ''
      billingCycle = body.billing_cycle === 'yearly' ? 'yearly' : body.billing_cycle === 'monthly' ? 'monthly' : null
      if (!planCode || !billingCycle) return json({ error: 'A valid plan and billing cycle are required' }, 400, req)
      const { data: tiers, error: pricingError } = await admin.rpc('get_pricing_tiers')
      if (pricingError || !Array.isArray(tiers)) return json({ error: 'Pricing is temporarily unavailable' }, 503, req)
      const tier = tiers.find((row: any) => String(row?.plan_code || '').toLowerCase() === planCode)
      if (!tier) return json({ error: 'Plan not found' }, 400, req)
      const baseCents = Number(billingCycle === 'yearly' ? tier.yearly_cents : tier.monthly_cents)
      if (!Number.isFinite(baseCents) || baseCents <= 0) return json({ error: 'Plan price is invalid' }, 503, req)
      // Price and VAT are computed server-side; client-supplied amount is ignored.
      amountKobo = Math.round(baseCents * 1.075)
      currency = String(tier.currency || 'NGN').toUpperCase()
      planName = typeof tier.display_name === 'string' ? tier.display_name.slice(0, 120) : planCode
      email = user.email || email
    }

    if (!businessId || !email || !Number.isFinite(amountKobo) || amountKobo <= 0) return json({ error: 'Business and payment details are required' }, 400, req)
    const { data: membership } = await admin.from('staff').select('id').eq('user_id', user.id).eq('business_id', businessId).eq('is_active', true).limit(1)
    if (!membership?.length) return json({ error: 'Not authorized for this business' }, 403, req)

    const reference = `avz_${crypto.randomUUID().replace(/-/g, '')}`
    const paystackRes = await fetch('https://api.paystack.co/transaction/initialize', {
      method: 'POST',
      headers: { Authorization: `Bearer ${secret}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, amount: amountKobo, currency, reference, callback_url: Deno.env.get('PAYSTACK_CALLBACK_URL') || undefined, metadata: { business_id: businessId, invoice_id: invoiceId || null, kind, plan_code: planCode, billing_cycle: billingCycle, plan_name: planName, source: 'avenize' } }),
      signal: AbortSignal.timeout(10_000),
    })
    const paystack = await paystackRes.json().catch(() => null)
    if (!paystackRes.ok || !paystack?.status) return json({ error: 'Paystack initialize failed' }, 502, req)
    const { error: ledgerError } = await admin.from('payment_transactions').insert({ business_id: businessId, user_id: user.id, provider: 'paystack', provider_reference: reference, kind, plan_code: planCode, billing_cycle: billingCycle, amount_cents: amountKobo, currency, status: 'pending', metadata: { invoice_id: invoiceId || null, plan_name: planName, source: 'avenize' } })
    if (ledgerError) return json({ error: 'Failed to record pending payment' }, 500, req)
    return json({ success: true, authorization_url: paystack.data.authorization_url, access_code: paystack.data.access_code, reference }, 200, req)
  } catch (err) {
    console.error('[paystack-initialize]', err)
    return json({ error: 'Unexpected payment initialization error' }, 500, req)
  }
})
