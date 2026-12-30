import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { getCorsHeaders } from '../_shared/security.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const EMAIL_SERVICE_TIMEOUT_MS = 15000

const json = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

async function fetchWithTimeout(input: RequestInfo | URL, init: RequestInit = {}, timeoutMs = EMAIL_SERVICE_TIMEOUT_MS): Promise<Response> {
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

  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return json({ error: 'Server configuration incomplete' }, 500, corsHeaders)

  const auth = req.headers.get('Authorization') || ''
  const token = auth.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const admin = createClient(url, serviceKey)
  const userClient = createClient(url, serviceKey, { global: { headers: { Authorization: auth } } })
  const { data: userData, error: userError } = await userClient.auth.getUser()
  if (userError || !userData.user) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status, corsHeaders)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['campaignId']).length) return json({ error: 'Unknown request fields' }, 400, corsHeaders)
  const campaignId = typeof body.campaignId === 'string' ? body.campaignId.trim() : ''
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(campaignId)) return json({ error: 'campaignId is invalid' }, 400, corsHeaders)

  // A user can belong to several businesses. Never select an arbitrary first
  // staff row: resolve the campaign only inside the caller's active tenants,
  // then authorize the matching membership before reading or mutating it.
  const { data: staffRows, error: staffError } = await admin.from('staff')
    .select('id,business_id,is_active,active,role')
    .eq('user_id', userData.user.id)
  if (staffError) return json({ error: 'Unable to resolve membership' }, 500, corsHeaders)
  const activeStaffRows = (staffRows || []).filter((row: { is_active?: boolean | null; active?: boolean | null }) =>
    row.active === true && row.is_active !== false
  )

  // Resolve one unambiguous role per business before touching campaign data.
  // Conflicting duplicate memberships are excluded rather than selecting an
  // arbitrary row; only elevated roles contribute to the campaign query scope.
  const rolesByBusiness = new Map<string, Set<string>>()
  for (const row of activeStaffRows as Array<{ business_id?: string | null; role?: string | null }>) {
    if (typeof row.business_id !== 'string' || !row.business_id) continue
    const roles = rolesByBusiness.get(row.business_id) || new Set<string>()
    roles.add(typeof row.role === 'string' ? row.role : '')
    rolesByBusiness.set(row.business_id, roles)
  }
  const authorizedStaffRows = Array.from(rolesByBusiness.entries()).flatMap(([businessId, roles]) => {
    if (roles.size !== 1) return []
    const role = [...roles][0]
    if (!['owner', 'admin', 'manager'].includes(role)) return []
    return [{ business_id: businessId, role }]
  })
  const authorizedBusinessIds = authorizedStaffRows.map((row) => row.business_id)
  if (!authorizedBusinessIds.length) return json({ error: 'Owner, admin, or manager membership required' }, 403, corsHeaders)

  const { data: campaign, error: campaignError } = await admin.from('email_campaigns')
    .select('*')
    .eq('id', campaignId)
    .in('business_id', authorizedBusinessIds)
    .maybeSingle()
  if (campaignError) return json({ error: 'Failed to load campaign' }, 500, corsHeaders)
  if (!campaign) return json({ error: 'Campaign not found' }, 404, corsHeaders)

  const staff = authorizedStaffRows.find((row) => row.business_id === campaign.business_id)
  if (!staff) return json({ error: 'Not authorized for this campaign business' }, 403, corsHeaders)
  if (!['owner', 'admin', 'manager'].includes(staff.role)) return json({ error: 'Only an owner, admin, or manager can send campaigns' }, 403, corsHeaders)
  if (!['draft', 'scheduled'].includes(campaign.status)) return json({ error: `Campaign cannot be sent from ${campaign.status} status` }, 409, corsHeaders)

  const { data: contacts, error: contactsError } = await admin.from('email_contacts').select('id,email,first_name,last_name,status').eq('business_id', staff.business_id).eq('status', 'active').not('email', 'is', null)
  if (contactsError) return json({ error: 'Failed to load recipients' }, 500, corsHeaders)
  if (!contacts?.length) return json({ error: 'No active email contacts' }, 409, corsHeaders)

  // Claim the campaign atomically. Two concurrent requests must not enqueue and send it twice.
  const { data: claimedCampaign, error: claimError } = await admin.from('email_campaigns')
    .update({ status: 'sending', contact_count: contacts.length })
    .eq('id', campaign.id)
    .eq('business_id', staff.business_id)
    .in('status', ['draft', 'scheduled'])
    .select('id')
    .maybeSingle()
  if (claimError) return json({ error: 'Failed to claim campaign for sending' }, 500, corsHeaders)
  if (!claimedCampaign) return json({ error: 'Campaign is already being sent or is no longer sendable' }, 409, corsHeaders)

  const queuedEvents: Array<{ eventId: string; sendId: string }> = []
  const errors: string[] = []
  for (const contact of contacts) {
    const { data: sendRow, error: sendError } = await admin.from('email_sends').insert({ campaign_id: campaign.id, contact_id: contact.id, email: contact.email, status: 'queued' }).select('id').single()
    if (sendError || !sendRow) { errors.push('queue_failed'); continue }
    const payload = { campaign_id: campaign.id, email_send_id: sendRow.id, first_name: contact.first_name || '', last_name: contact.last_name || '', content_html: campaign.content_html || '', content_text: campaign.content_text || '', preheader: campaign.preheader || '' }
    const { data: event, error: eventError } = await admin.from('email_events').insert({ business_id: staff.business_id, recipient: contact.email, template: 'campaign_delivery', subject: campaign.subject, payload, status: 'queued' }).select('id').single()
    if (eventError || !event) {
      await admin.from('email_sends').update({ status: 'failed' }).eq('id', sendRow.id)
      errors.push('event_enqueue_failed')
      continue
    }
    queuedEvents.push({ eventId: event.id, sendId: sendRow.id })
  }

  // Process only this campaign's event IDs. Draining the global queue here could
  // consume the batch on unrelated mail and falsely mark this campaign as sent.
  let sent = 0
  let failed = errors.length
  let pending = 0
  for (const queued of queuedEvents) {
    try {
      const response = await fetchWithTimeout(`${url}/functions/v1/email-service`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({ action: 'send', emailEventId: queued.eventId }),
      })
      const result = await response.json().catch(() => null) as { status?: string } | null
      if (response.ok && result?.status === 'sent') {
        sent++
      } else if (result?.status === 'failed' || result?.status === 'missing' || !response.ok) {
        failed++
      } else {
        pending++
      }
    } catch {
      // The email event remains in the queue for normal recovery; do not claim sent.
      pending++
    }
  }

  // Never label a campaign sent when any recipient failed. Use paused for a
  // completed batch with failures (including zero successful sends); keep
  // sending only while outcomes are genuinely pending recovery.
  // The email service also calls this reconciler after asynchronous recovery.
  // Do not overwrite a newer provider outcome with this request's stale counters.
  const { data: summary, error: reconcileError } = await admin.rpc('reconcile_email_campaign', { p_campaign_id: campaign.id })
  if (reconcileError || !summary) return json({ error: 'Delivery attempts finished but campaign status could not be reconciled', campaignId: campaign.id, sent, failed, pending }, 500, corsHeaders)
  return json(summary, 200, corsHeaders)
})
