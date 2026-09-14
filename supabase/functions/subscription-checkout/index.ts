import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const PAYSTACK_SECRET_KEY = Deno.env.get('PAYSTACK_SECRET_KEY')
const SUPABASE_URL = Deno.env.get('SUPABASE_URL')
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
const APP_URL = Deno.env.get('APP_URL') ?? 'https://avenize.com'
const VAT_RATE = 0.075
const FALLBACK: Record<string, { monthly: number; yearly: number; name: string }> = {
  starter: { monthly: 1500000, yearly: 15000000, name: 'Starter' },
  team: { monthly: 4800000, yearly: 48000000, name: 'Team' },
  business: { monthly: 11200000, yearly: 112000000, name: 'Business' },
  pro: { monthly: 18600000, yearly: 186000000, name: 'Pro' },
  scale: { monthly: 38000000, yearly: 380000000, name: 'Scale' },
}
const json = (body: unknown, status = 200, req?: Request) => {
  const headers = req ? getCorsHeaders(req) : getCorsHeaders(new Request(APP_URL))
  return new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } })
}

Deno.serve(async (req) => {
  const cors = getCorsHeaders(req)
  if (!isAllowedOrigin(req)) return json({ error: 'Origin not allowed' }, 403, req)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405, req)
  try {
    if (!PAYSTACK_SECRET_KEY || !SUPABASE_URL || !SERVICE_ROLE_KEY) return json({ error: 'Payment configuration unavailable' }, 503, req)
    const auth = req.headers.get('Authorization')
    if (!auth?.startsWith('Bearer ')) return json({ error: 'Unauthorized' }, 401, req)
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY)
    const { data: { user }, error: authError } = await admin.auth.getUser(auth.slice(7))
    if (authError || !user) return json({ error: 'Unauthorized' }, 401, req)
    const { data: staff, error: staffError } = await admin.from('staff').select('id,business_id,role,is_active,active').eq('user_id', user.id).maybeSingle()
    if (staffError || !staff || staff.is_active === false || staff.active === false) return json({ error: 'Active business membership required' }, 403, req)
    const body = await req.json().catch(() => ({}))
    const planCode = typeof body.plan_code === 'string' ? body.plan_code.trim().toLowerCase() : ''
    const billing = body.billing_cycle === 'yearly' ? 'yearly' : body.billing_cycle === 'monthly' ? 'monthly' : null
    const fallback = FALLBACK[planCode]
    if (!fallback || !billing) return json({ error: 'Invalid paid plan or billing cycle' }, 400, req)
    let baseAmountKobo = billing === 'yearly' ? fallback.yearly : fallback.monthly
    let planName = fallback.name
    const { data: tier } = await admin.from('pricing_tiers').select('display_name,founding_monthly_cents,founding_yearly_cents,future_monthly_cents,future_yearly_cents,founding_period_ends_at,is_sellable').eq('plan_code', planCode).maybeSingle()
    if (tier?.is_sellable) {
      const ended = tier.founding_period_ends_at && new Date(tier.founding_period_ends_at) < new Date()
      const price = billing === 'yearly' ? (ended ? tier.future_yearly_cents : tier.founding_yearly_cents) : (ended ? tier.future_monthly_cents : tier.founding_monthly_cents)
      if (typeof price === 'number') baseAmountKobo = price
      if (tier.display_name) planName = tier.display_name
    }
    if (!user.email) return json({ error: 'Account email is required for payment' }, 400, req)
    const vatKobo = Math.round(baseAmountKobo * VAT_RATE)
    const amountKobo = baseAmountKobo + vatKobo
    const reference = `avz_sub_${crypto.randomUUID().replaceAll('-', '')}`
    const callbackUrl = `${APP_URL}/upgrade?plan=${encodeURIComponent(planCode)}&billing=${billing}`
    const paystack = await fetch('https://api.paystack.co/transaction/initialize', { method: 'POST', headers: { Authorization: `Bearer ${PAYSTACK_SECRET_KEY}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ email: user.email, amount: amountKobo, currency: 'NGN', reference, callback_url: callbackUrl, metadata: { business_id: staff.business_id, plan_code: planCode, plan_name: planName, billing_cycle: billing, base_amount_kobo: baseAmountKobo, vat_rate: VAT_RATE, vat_kobo: vatKobo, gross_amount_kobo: amountKobo, source: 'avenize_subscription_checkout' } }), signal: AbortSignal.timeout(10_000) })
    const result = await paystack.json().catch(() => null)
    if (!paystack.ok || !result?.status || !result.data?.authorization_url) return json({ error: 'Payment provider rejected checkout' }, 502, req)
    const paymentMetadata = { business_id: staff.business_id, plan_code: planCode, plan_name: planName, billing_cycle: billing, base_amount_kobo: baseAmountKobo, vat_rate: VAT_RATE, vat_kobo: vatKobo, gross_amount_kobo: amountKobo, source: 'avenize_subscription_checkout', paystack_access_code: result.data.access_code ?? null }
    const { error: txError } = await admin.from('payment_transactions').insert({ business_id: staff.business_id, user_id: user.id, provider: 'paystack', provider_reference: reference, kind: 'subscription_checkout', plan_code: planCode, billing_cycle: billing, amount_cents: amountKobo, currency: 'NGN', status: 'processing', metadata: paymentMetadata })
    if (txError) throw txError
    const { error: attemptError } = await admin.from('subscription_provider_attempts').insert({ business_id: staff.business_id, provider: 'paystack', operation: 'subscription_checkout', idempotency_key: reference, status: 'pending', provider_reference: reference, amount_cents: amountKobo, currency: 'NGN' })
    if (attemptError) throw attemptError
    return json({ checkout_url: result.data.authorization_url, reference, baseAmountKobo, vatKobo, vatRate: VAT_RATE, amountKobo }, 200, req)
  } catch (error) {
    console.error('subscription-checkout error', error)
    return json({ error: 'Unable to create checkout' }, 500, req)
  }
})
