import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { canManageBillingRole, isActiveStaffMembership } from '../_shared/billingAccess.ts'

const cors = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, authorization',
}
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: cors })

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const apiKey = Deno.env.get('PADDLE_API_KEY')
  const environment = (Deno.env.get('PADDLE_ENVIRONMENT') || 'sandbox').toLowerCase()
  if (!supabaseUrl || !serviceKey || !apiKey) return json({ error: 'Paddle verification is not configured' }, 503)

  const token = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  const admin = createClient(supabaseUrl, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['reference']).length) return json({ error: 'Unknown request fields' }, 400)
  if (typeof body.reference !== 'string' || !body.reference.trim() || body.reference.length > 200) {
    return json({ error: 'reference is required' }, 400)
  }
  const reference = body.reference.trim()

  const ledgerColumns = 'id,business_id,user_id,status,plan_code,billing_cycle,amount_cents,currency,paid_at,provider_reference,metadata'
  const { data: providerReferenceLedger, error: providerReferenceError } = await admin
    .from('payment_transactions')
    .select(ledgerColumns)
    .eq('provider', 'paddle')
    .eq('provider_reference', reference)
    .limit(1)
    .maybeSingle()

  if (providerReferenceError) return json({ error: 'Could not read payment ledger' }, 500)

  let ledger = providerReferenceLedger
  if (!ledger) {
    // JSON containment safely encodes the caller-supplied value. Do not interpolate
    // an untrusted reference into PostgREST's filter-expression grammar.
    const { data: internalReferenceLedger, error: internalReferenceError } = await admin
      .from('payment_transactions')
      .select(ledgerColumns)
      .eq('provider', 'paddle')
      .contains('metadata', { internal_reference: reference })
      .limit(1)
      .maybeSingle()

    if (internalReferenceError) return json({ error: 'Could not read payment ledger' }, 500)
    ledger = internalReferenceLedger
  }

  if (!ledger) return json({ error: 'Unknown payment reference' }, 404)

  const { data: membership, error: membershipError } = await admin
    .from('staff')
    .select('id, role, is_active, active')
    .eq('user_id', user.id)
    .eq('business_id', ledger.business_id)
    .maybeSingle()
  if (membershipError || !isActiveStaffMembership(membership) || !canManageBillingRole(membership?.role)) {
    return json({ error: 'Only an active business owner or admin can view billing details' }, 403)
  }

  let status = ledger.status as string
  let providerStatus: string | null = null

  const transactionId = String(ledger.provider_reference || '')
  if (transactionId && !transactionId.startsWith('avz_paddle_')) {
    const baseUrl = environment === 'sandbox' ? 'https://sandbox-api.paddle.com' : 'https://api.paddle.com'
    try {
      const response = await fetch(`${baseUrl}/transactions/${encodeURIComponent(transactionId)}`, {
        headers: { Authorization: `Bearer ${apiKey}`, 'Paddle-Version': '1' },
      })
      const payload = await response.json().catch(() => null)
      if (response.ok && payload?.data) providerStatus = String(payload.data.status || '')
    } catch {
      // The webhook remains the source of entitlement truth if the provider lookup is unavailable.
    }
  }

  if (status !== 'success' && providerStatus === 'completed') {
    // Paddle webhook settlement is authoritative; do not grant access from the browser.
    status = 'processing'
  }

  return json({
    reference,
    status: status === 'success' ? 'success' : ['failed', 'refunded'].includes(status) ? status : 'processing',
    providerStatus,
    planCode: ledger.plan_code,
    billingCycle: ledger.billing_cycle,
    amountCents: ledger.amount_cents,
    currency: ledger.currency,
    paidAt: ledger.paid_at,
  })
})
