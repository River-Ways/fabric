import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const json = (body: unknown, status = 200, headers: Record<string, string> = {}) => new Response(JSON.stringify(body), {
  status,
  headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
})

serve(async (req) => {
  const cors = getCorsHeaders(req)
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (!isAllowedOrigin(req)) return json({ error: 'Origin not allowed' }, 403, cors)
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return json({ error: 'Server configuration incomplete' }, 500, cors)

  const auth = req.headers.get('Authorization') || ''
  const token = auth.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, cors)

  const admin = createClient(url, serviceKey)
  const { data: userData, error: userError } = await admin.auth.getUser(token)
  if (userError || !userData.user) return json({ error: 'Unauthorized' }, 401, cors)

  const { data: staffRows, error: staffError } = await admin
    .from('staff')
    .select('id,business_id,role,is_active,active')
    .eq('user_id', userData.user.id)
    .limit(1)
  if (staffError) return json({ error: 'Unable to resolve membership' }, 500, cors)
  const staff = staffRows?.[0]
  if (!staff || staff.is_active === false || staff.active === false) return json({ error: 'Active business membership required' }, 403, cors)

  // Bulk outbound communication is a high-impact mutation: owner/admin only.
  if (!['owner', 'admin'].includes(String(staff.role || '').toLowerCase())) return json({ error: 'Campaign sending requires an owner or admin role' }, 403, cors)

  const { data: velocity, error: velocityError } = await admin.rpc('check_auth_rate_limit', {
    p_identifier: `campaign-send:${userData.user.id}`,
    p_action: 'campaign_send',
    p_max_attempts: 10,
    p_window_seconds: 3600,
    p_lockout_seconds: 3600,
  })
  if (velocityError) return json({ error: 'Campaign sending is temporarily unavailable' }, 503, cors)
  const verdict = Array.isArray(velocity) ? velocity[0] : velocity
  if (!verdict?.allowed) return json({ error: 'Too many campaign sends. Please try again later.' }, 429, cors)

  const body = await req.json().catch(() => ({}))
  const campaignId = String(body.campaignId || '').trim()
  if (!campaignId || campaignId.length > 128) return json({ error: 'campaignId is required' }, 400, cors)

  const { data: campaign, error: campaignError } = await admin.from('email_campaigns').select('*').eq('id', campaignId).eq('business_id', staff.business_id).maybeSingle()
  if (campaignError) return json({ error: 'Failed to load campaign' }, 500, cors)
  if (!campaign) return json({ error: 'Campaign not found' }, 404, cors)
  if (!['draft', 'scheduled'].includes(campaign.status)) return json({ error: 'Campaign cannot be sent in its current state' }, 409, cors)

  const { data: contacts, error: contactsError } = await admin.from('email_contacts').select('id,email,first_name,last_name,status').eq('business_id', staff.business_id).eq('status', 'active').not('email', 'is', null)
  if (contactsError) return json({ error: 'Failed to load recipients' }, 500, cors)
  if (!contacts?.length) return json({ error: 'No active email contacts' }, 409, cors)

  await admin.from('email_campaigns').update({ status: 'sending', contact_count: contacts.length }).eq('id', campaign.id).eq('business_id', staff.business_id)

  let sent = 0
  const errors: string[] = []
  for (const contact of contacts) {
    const { data: sendRow, error: sendError } = await admin.from('email_sends').insert({ campaign_id: campaign.id, contact_id: contact.id, email: contact.email, status: 'queued' }).select('id').single()
    if (sendError || !sendRow) { errors.push('queue'); continue }
    const payload = { first_name: contact.first_name || '', last_name: contact.last_name || '', content_html: campaign.content_html || '', content_text: campaign.content_text || '', preheader: campaign.preheader || '' }
    const { data: event, error: eventError } = await admin.from('email_events').insert({ business_id: staff.business_id, recipient: contact.email, template: 'campaign_delivery', subject: campaign.subject, payload, status: 'queued' }).select('id').single()
    if (eventError || !event) { await admin.from('email_sends').update({ status: 'failed' }).eq('id', sendRow.id); errors.push('event'); continue }
    sent++
  }

  const { error: processError } = await fetch(`${url}/functions/v1/email-service`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ action: 'process', limit: Math.min(sent, 100) }),
    signal: AbortSignal.timeout(10_000),
  }).then(async r => r.ok ? { error: null } : { error: 'email processing failed' }).catch(() => ({ error: 'email processing failed' }))
  const finalStatus = sent > 0 && !processError ? 'sent' : sent > 0 ? 'sending' : 'cancelled'
  await admin.from('email_campaigns').update({ status: finalStatus, sent_count: sent, sent_at: finalStatus === 'sent' ? new Date().toISOString() : null, updated_at: new Date().toISOString() }).eq('id', campaign.id).eq('business_id', staff.business_id)
  return json({ campaignId: campaign.id, sent, failed: errors.length, status: finalStatus, errors: errors.slice(0, 10) }, 200, cors)
})
