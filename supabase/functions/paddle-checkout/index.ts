import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const VALID_PLANS = ['starter', 'team', 'business', 'pro', 'scale']
const PADDLE_API_VERSION = '1'

type BillingCycle = 'monthly' | 'yearly'

const cors = { 'Content-Type': 'application/json', 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Access-Control-Allow-Headers': 'content-type, authorization' }
const json = (body: unknown, status = 200, headers: Record<string, string> = cors) => new Response(JSON.stringify(body), { status, headers })

function priceEnvKey(plan: string, billing: BillingCycle) {
  return `PADDLE_PRICE_${plan.toUpperCase()}_${billing.toUpperCase()}`
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const apiKey = Deno.env.get('PADDLE_API_KEY')
  const environment = (Deno.env.get('PADDLE_ENVIRONMENT') || 'sandbox').toLowerCase()
  const baseUrl = environment === 'sandbox' ? 'https://sandbox-api.paddle.com' : 'https://api.paddle.com'
  const appUrl = (Deno.env.get('APP_URL') || 'https://app.avenize.com').replace(/\/$/, '')

  if (!apiKey) return json({ error: 'Paddle is not configured' }, 503)
  if (appUrl === 'https://app.avenize.com' && environment !== 'production') {
    return json({ error: 'USD checkout is unavailable until live Paddle billing is configured' }, 503)
  }

  const callerJwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const admin = createClient(supabaseUrl, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(callerJwt)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401)

  const { data: staffRows } = await admin
    .from('staff')
    .select('id,role,business_id,email')
    .eq('user_id', user.id)
    .eq('active', true)
    .eq('is_active', true)
    .limit(1)
  const staff = staffRows?.[0]
  if (!staff?.business_id) return json({ error: 'No business membership' }, 403)
  if (!['owner', 'admin'].includes(staff.role)) return json({ error: 'Only a business owner or admin can change the plan' }, 403)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['nativeApp', 'planCode', 'billingCycle', 'attribution']).length) {
    return json({ error: 'Unknown request fields' }, 400)
  }
  if (body.nativeApp !== undefined && typeof body.nativeApp !== 'boolean') return json({ error: 'Invalid nativeApp value' }, 400)
  const nativeApp = body.nativeApp === true
  if (typeof body.planCode !== 'string' || !VALID_PLANS.includes(body.planCode)) return json({ error: 'Invalid plan' }, 400)
  const planCode = body.planCode
  if (body.billingCycle !== undefined && body.billingCycle !== 'monthly' && body.billingCycle !== 'yearly') {
    return json({ error: 'Invalid billing cycle' }, 400)
  }
  const billingCycle: BillingCycle = body.billingCycle === 'yearly' ? 'yearly' : 'monthly'
  if (body.attribution !== undefined && body.attribution !== null) {
    const allowedAttributionKeys = ['source', 'medium', 'campaign', 'term', 'content', 'gclid', 'fbclid', 'ttclid', 'msclkid', 'referrer', 'landingPath', 'firstSource', 'firstMedium', 'firstCampaign', 'firstTerm', 'firstContent', 'firstGclid', 'firstFbclid', 'firstTtclid', 'firstMsclkid', 'firstReferrer', 'firstLandingPath']
    if (typeof body.attribution !== 'object' || Array.isArray(body.attribution)) return json({ error: 'Invalid attribution object' }, 400)
    const attributionFields = body.attribution as Record<string, unknown>
    if (Object.keys(attributionFields).some((key) => !allowedAttributionKeys.includes(key)) || Object.values(attributionFields).some((value) => value !== null && typeof value !== 'string')) {
      return json({ error: 'Invalid attribution fields' }, 400)
    }
  }

  const priceId = Deno.env.get(priceEnvKey(planCode, billingCycle))
  if (!priceId) return json({ error: `Paddle price is not configured for ${planCode} ${billingCycle}` }, 503)

  const { data: tier, error: tierError } = await admin
    .from('pricing_tiers')
    .select('display_name,usd_founding_monthly_cents,usd_founding_yearly_cents,usd_future_monthly_cents,usd_future_yearly_cents,founding_period_ends_at,is_sellable')
    .eq('plan_code', planCode)
    .maybeSingle()
  if (tierError || !tier?.is_sellable) return json({ error: 'Plan is not available' }, 400)

  const foundingEnded = tier.founding_period_ends_at && new Date(tier.founding_period_ends_at) < new Date()
  const catalogCents = billingCycle === 'yearly'
    ? (foundingEnded ? tier.usd_future_yearly_cents : tier.usd_founding_yearly_cents)
    : (foundingEnded ? tier.usd_future_monthly_cents : tier.usd_founding_monthly_cents)
  if (typeof catalogCents !== 'number') return json({ error: 'USD pricing is not configured' }, 503)

  let paddlePrice: any = null
  try {
    const priceResponse = await fetch(`${baseUrl}/prices/${encodeURIComponent(priceId)}`, {
      headers: { Authorization: `Bearer ${apiKey}`, 'Paddle-Version': PADDLE_API_VERSION },
      signal: AbortSignal.timeout(10000),
    })
    const pricePayload = await priceResponse.json().catch(() => null)
    if (!priceResponse.ok || !pricePayload?.data) return json({ error: 'Paddle price could not be verified' }, 502)
    paddlePrice = pricePayload.data
  } catch {
    return json({ error: 'Paddle price verification failed' }, 502)
  }

  const providerAmount = Number(paddlePrice?.unit_price?.amount)
  const providerCurrency = String(paddlePrice?.unit_price?.currency_code || '').toUpperCase()
  const providerCycle = paddlePrice?.billing_cycle?.interval === 'year' ? 'yearly'
    : paddlePrice?.billing_cycle?.interval === 'month' ? 'monthly' : null
  if (!Number.isSafeInteger(providerAmount) || providerAmount <= 0 || providerCurrency !== 'USD' ||
      providerAmount !== catalogCents || providerCycle !== billingCycle ||
      paddlePrice?.billing_cycle?.frequency !== 1) {
    return json({ error: 'Configured Paddle price does not match the Avenize USD catalog' }, 409)
  }

  const reference = `avz_paddle_${crypto.randomUUID().replace(/-/g, '')}`
  const attribution = body.attribution && typeof body.attribution === 'object' ? body.attribution : null
  const customData = {
    business_id: staff.business_id,
    plan_code: planCode,
    billing_cycle: billingCycle,
    source: 'avenize_subscription_checkout',
    provider: 'paddle',
    internal_reference: reference,
    user_id: user.id,
    currency: 'USD',
    pricing_region: 'international',
    ...(attribution ? { attribution } : {}),
  }

  const { error: insertError } = await admin.from('payment_transactions').insert({
    business_id: staff.business_id,
    user_id: user.id,
    provider: 'paddle',
    provider_reference: reference,
    kind: 'subscription_checkout',
    plan_code: planCode,
    billing_cycle: billingCycle,
    amount_cents: null,
    currency: 'USD',
    status: 'pending',
    metadata: { ...customData, paddle_price_id: priceId, expected_price_cents: catalogCents, environment },
  })
  if (insertError) return json({ error: insertError.message }, 500)

  let paddleResponse: Response
  try {
    paddleResponse = await fetch(`${baseUrl}/transactions`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
        'Paddle-Version': PADDLE_API_VERSION,
      },
      body: JSON.stringify({
        items: [{ price_id: priceId, quantity: 1 }],
        collection_mode: 'automatic',
        enable_checkout: true,
        custom_data: customData,
        checkout: { url: `${appUrl}/app/subscription?provider=paddle&reference=${encodeURIComponent(reference)}${nativeApp ? '&nativeReturn=1' : ''}` },
      }),
      signal: AbortSignal.timeout(10000),
    })
  } catch {
    await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...customData, paddle_price_id: priceId, expected_price_cents: catalogCents, init_error: 'Paddle request failed' } })
      .eq('provider', 'paddle').eq('provider_reference', reference)
    return json({ error: 'Paddle initialization failed' }, 502)
  }

  const paddleBody = await paddleResponse.json().catch(() => null)
  const transaction = paddleBody?.data
  if (!paddleResponse.ok || !transaction?.id) {
    const message = paddleBody?.error?.detail || paddleBody?.error?.message || 'Paddle transaction creation failed'
    await admin.from('payment_transactions').update({ status: 'failed', metadata: { ...customData, paddle_price_id: priceId, expected_price_cents: catalogCents, init_error: message } })
      .eq('provider', 'paddle').eq('provider_reference', reference)
    return json({ error: message }, 502)
  }

  const { data: linked, error: linkError } = await admin.from('payment_transactions').update({
    provider_reference: transaction.id,
    metadata: { ...customData, paddle_price_id: priceId, expected_price_cents: catalogCents, checkout_url: transaction.checkout?.url || null },
    status: 'processing',
  }).eq('provider', 'paddle').eq('provider_reference', reference)
    .eq('status', 'pending').select('id')
  if (linkError || !linked?.length) {
    // Paddle may have created a transaction, but a lost reference in the
    // ledger means the webhook cannot safely activate this subscription.
    // Never return a checkout URL and pretend the reference was persisted.
    return json({ error: 'Paddle checkout reference could not be stored. Contact support before retrying.' }, 503)
  }

  return json({
    transactionId: transaction.id,
    checkoutUrl: transaction.checkout?.url || null,
    reference,
    currency: 'USD',
  }, 200)
})
