// subscription-management — Paystack checkout, server-controlled.
// NGN is the default domestic rail. USD is available for international pricing
// when the Avenize Paystack merchant account has USD enabled.

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { buildCheckoutMetadata, sanitizeAttribution } from '../_shared/paymentsCore.ts'
import { getCorsHeaders } from '../_shared/security.ts'

const VALID_PLANS = ['starter', 'team', 'business', 'pro', 'scale']
const PAYSTACK_TIMEOUT_MS = 10000

type CheckoutCurrency = 'NGN' | 'USD'

function json(body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })
}

async function fetchWithTimeout(input: RequestInfo | URL, init: RequestInit = {}, timeoutMs = PAYSTACK_TIMEOUT_MS): Promise<Response> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  try {
    return await fetch(input, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
  }
}

serve(async (req) => {
  const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, corsHeaders)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const paystackSecret = Deno.env.get('PAYSTACK_SECRET_KEY')
  const appUrl = (Deno.env.get('APP_URL') || 'https://avenize.com').replace(/\/$/, '')

  const authHeader = req.headers.get('Authorization') || ''
  const callerJwt = authHeader.replace(/^Bearer\s+/i, '')
  const admin = createClient(supabaseUrl, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(callerJwt)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const { data: staffRows } = await admin
    .from('staff')
    .select('id, role, business_id, email')
    .eq('user_id', user.id)
    .eq('active', true)
    .limit(1)
  const staff = staffRows?.[0]
  if (!staff?.business_id) return json({ error: 'No business membership' }, 403, corsHeaders)

  const body = await req.json().catch(() => ({}))
  const action = String(body.action || '')

  if (action === 'status') {
    const [{ data: sub }, { data: txs }] = await Promise.all([
      admin.from('business_subscriptions').select('*').eq('business_id', staff.business_id).maybeSingle(),
      admin.from('payment_transactions').select('*').eq('business_id', staff.business_id).order('created_at', { ascending: false }).limit(10),
    ])
    return json({ subscription: sub ?? null, transactions: txs ?? [] }, 200, corsHeaders)
  }

  if (!['owner', 'admin'].includes(staff.role)) return json({ error: 'Only a business owner or admin can change the plan' }, 403, corsHeaders)

  if (action === 'cancel') {
    const { error } = await admin.from('business_subscriptions').update({ cancel_at_period_end: true, updated_at: new Date().toISOString() }).eq('business_id', staff.business_id)
    if (error) return json({ error: error.message }, 500, corsHeaders)
    return json({ ok: true, message: 'Subscription will cancel at the end of the paid period' }, 200, corsHeaders)
  }

  if (action !== 'createCheckout') return json({ error: 'Unknown action' }, 400, corsHeaders)

  const planCode = String(body.planCode || '')
  const billingCycle = body.billingCycle === 'yearly' ? 'yearly' : 'monthly'
  const currency: CheckoutCurrency = String(body.currency || 'NGN').toUpperCase() === 'USD' ? 'USD' : 'NGN'
  if (!VALID_PLANS.includes(planCode)) return json({ error: 'Invalid plan' }, 400, corsHeaders)
  if (!paystackSecret) return json({ error: 'Payments are not configured' }, 503, corsHeaders)

  const { data: priceCents, error: priceError } = await admin.rpc(
    currency === 'USD' ? 'plan_price_usd_cents' : 'plan_price_cents',
    { p_plan_code: planCode, p_billing_cycle: billingCycle },
  )
  if (priceError || !priceCents) return json({ error: currency === 'USD' ? 'USD international pricing is not currently enabled' : 'Could not determine plan price' }, 500, corsHeaders)

  const tenMinutesAgo = new Date(Date.now() - 10 * 60 * 1000).toISOString()
  const { data: existing } = await admin
    .from('payment_transactions')
    .select('provider_reference, metadata')
    .eq('business_id', staff.business_id)
    .eq('plan_code', planCode)
    .eq('billing_cycle', billingCycle)
    .eq('currency', currency)
    .in('status', ['pending', 'processing'])
    .gte('created_at', tenMinutesAgo)
    .order('created_at', { ascending: false })
    .limit(1)
  const existingTx = existing?.[0]
  if (existingTx?.metadata?.authorization_url) return json({ reference: existingTx.provider_reference, authorizationUrl: existingTx.metadata.authorization_url, reused: true, currency }, 200, corsHeaders)

  const reference = `avz_${currency.toLowerCase()}_${crypto.randomUUID().replace(/-/g, '')}`
  const attribution = sanitizeAttribution(body.attribution)
  const metadata = {
    ...buildCheckoutMetadata(staff.business_id, planCode, billingCycle),
    currency,
    pricing_region: currency === 'USD' ? 'international' : 'nigeria',
    ...(attribution ? { attribution } : {}),
  }

  const { error: insertError } = await admin.from('payment_transactions').insert({
    business_id: staff.business_id,
    user_id: user.id,
    provider: 'paystack',
    provider_reference: reference,
    kind: 'subscription_checkout',
    plan_code: planCode,
    billing_cycle: billingCycle,
    amount_cents: priceCents,
    currency,
    status: 'pending',
    metadata,
  })
  if (insertError) return json({ error: insertError.message }, 500, corsHeaders)

  let initRes: Response
  try {
    initRes = await fetchWithTimeout('https://api.paystack.co/transaction/initialize', {
      method: 'POST',
      headers: { Authorization: `Bearer ${paystackSecret}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: staff.email || user.email,
        amount: priceCents,
        currency,
        reference,
        callback_url: `${appUrl}/app/subscription?reference=${reference}`,
        metadata,
      }),
    })
  } catch (error) {
    const message = error instanceof DOMException && error.name === 'AbortError' ? 'Paystack initialization timed out' : 'Paystack initialization failed'
    await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...metadata, init_error: message } }).eq('provider', 'paystack').eq('provider_reference', reference)
    return json({ error: message }, 504, corsHeaders)
  }

  const initBody = await initRes.json().catch(() => null)
  if (!initRes.ok || !initBody?.status || !initBody?.data?.authorization_url) {
    const message = initBody?.message || 'Paystack initialization failed'
    await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...metadata, init_error: message } }).eq('provider', 'paystack').eq('provider_reference', reference)
    return json({ error: message }, 502, corsHeaders)
  }

  await admin.from('payment_transactions').update({ status: 'processing', metadata: { ...metadata, authorization_url: initBody.data.authorization_url, access_code: initBody.data.access_code } }).eq('provider', 'paystack').eq('provider_reference', reference)
  return json({ reference, authorizationUrl: initBody.data.authorization_url, currency }, 200, corsHeaders)
})