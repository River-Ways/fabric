import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { getCorsHeaders } from '../_shared/security.ts'
import { canQueueTransactionalEmail, createTeamInviteUrl } from '../_shared/emailQueue.ts'

const APP_URL = 'https://app.avenize.com'
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function json(body: unknown, status = 200, headers: Record<string, string>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...headers, 'Content-Type': 'application/json' },
  })
}

Deno.serve(async (req) => {
  const headers = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, headers)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceKey) return json({ error: 'Email queue is not configured' }, 503, headers)

  const authorization = req.headers.get('Authorization') || ''
  const token = authorization.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, headers)

  const admin = createClient(supabaseUrl, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(token)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, headers)
  if (!user.email_confirmed_at) return json({ error: 'Verify your account email before sending workspace emails' }, 403, headers)

  const parsed = await parseStrictJsonObject(req)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, headers)
  const body = parsed.value
  if (rejectUnknownFields(body, ['business_id', 'template', 'invite_token']).length) {
    return json({ error: 'Unknown request fields' }, 400, headers)
  }

  const businessId = typeof body.business_id === 'string' ? body.business_id.trim() : ''
  const template = typeof body.template === 'string' ? body.template : ''
  if (!UUID_RE.test(businessId)) return json({ error: 'A valid business_id is required' }, 400, headers)
  if (template !== 'welcome' && template !== 'invite') return json({ error: 'Unsupported transactional template' }, 400, headers)

  const { data: staff, error: staffError } = await admin
    .from('staff')
    .select('role, is_active, active')
    .eq('business_id', businessId)
    .eq('user_id', user.id)
    .maybeSingle()
  if (staffError || !staff || !(staff.is_active ?? staff.active ?? true)) {
    return json({ error: 'Not authorized for this business' }, 403, headers)
  }

  const role = String(staff.role || '').toLowerCase()
  if (template === 'welcome' && !canQueueTransactionalEmail(role, template)) {
    return json({ error: 'Only the workspace owner can queue its welcome email' }, 403, headers)
  }

  const { data: business, error: businessError } = await admin
    .from('businesses')
    .select('name')
    .eq('id', businessId)
    .maybeSingle()
  if (businessError || !business) return json({ error: 'Business not found' }, 404, headers)
  const businessName = String(business.name || 'your organization').trim().slice(0, 160)

  let recipient = String(user.email || '').trim().toLowerCase()
  let payload: Record<string, unknown>

  if (template === 'welcome') {
    if (!recipient) return json({ error: 'Account email is unavailable' }, 400, headers)
    const displayName = String(user.user_metadata?.full_name || user.user_metadata?.name || recipient.split('@')[0] || 'there').slice(0, 120)
    payload = {
      product_name: 'Avenize',
      name: displayName,
      business_name: businessName,
      app_url: `${APP_URL}/app`,
    }
  } else {
    const inviteToken = typeof body.invite_token === 'string' ? body.invite_token.trim() : ''
    const inviteUrl = createTeamInviteUrl(inviteToken)
    if (!inviteUrl) return json({ error: 'A valid invitation token is required' }, 400, headers)

    const { data: invite, error: inviteError } = await admin
      .from('invites')
      .select('email, business_id, role, used, expires_at')
      .eq('token', inviteToken)
      .eq('business_id', businessId)
      .maybeSingle()
    if (inviteError || !invite) return json({ error: 'Invitation not found' }, 404, headers)
    if (invite.used) return json({ error: 'Invitation has already been accepted or revoked' }, 409, headers)
    if (!canQueueTransactionalEmail(role, template, invite.role)) {
      return json({ error: 'Your role cannot send this invitation' }, 403, headers)
    }
    if (invite.expires_at && new Date(invite.expires_at).getTime() < Date.now()) {
      return json({ error: 'Invitation has expired' }, 409, headers)
    }
    recipient = String(invite.email || '').trim().toLowerCase()
    if (!recipient || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(recipient)) {
      return json({ error: 'Invitation recipient is invalid' }, 400, headers)
    }
    const inviterName = String(user.user_metadata?.full_name || user.user_metadata?.name || user.email?.split('@')[0] || 'Your teammate').slice(0, 120)
    payload = {
      inviter_name: inviterName,
      business_name: businessName,
      invite_url: inviteUrl,
    }
  }

  // Bound invitation/welcome bursts per authenticated actor and tenant.
  const oneHourAgo = new Date(Date.now() - 60 * 60 * 1000).toISOString()
  const { count: hourlyCount, error: rateLimitError } = await admin
    .from('email_events')
    .select('id', { count: 'exact', head: true })
    .eq('business_id', businessId)
    .eq('user_id', user.id)
    .in('template', ['welcome', 'invite'])
    .gte('created_at', oneHourAgo)
  if (rateLimitError) {
    console.error('Transactional email rate-limit check failed:', rateLimitError.message)
    return json({ error: 'Unable to verify email sending limits' }, 503, headers)
  }
  if ((hourlyCount ?? 0) >= 100) {
    return json({ error: 'Transactional email hourly limit reached' }, 429, { ...headers, 'Retry-After': '3600' })
  }

  // Prevent repeated direct calls from generating a burst of duplicate
  // welcome/invitation messages for the same tenant, template and recipient.
  const dedupeSince = new Date(Date.now() - 5 * 60 * 1000).toISOString()
  const { data: recentEvent, error: recentEventError } = await admin
    .from('email_events')
    .select('id')
    .eq('business_id', businessId)
    .eq('template', template)
    .eq('recipient', recipient)
    .in('status', ['queued', 'processing', 'sent', 'delivered', 'opened', 'bounced', 'complained'])
    .gte('created_at', dedupeSince)
    .limit(1)
    .maybeSingle()
  if (recentEventError) {
    console.error('Transactional email deduplication check failed:', recentEventError.message)
    return json({ error: 'Unable to verify recent email activity' }, 503, headers)
  }
  if (recentEvent) {
    return json({ queued: true, event_id: recentEvent.id, deduplicated: true }, 200, headers)
  }

  const { data: eventId, error: queueError } = await admin.rpc('queue_email', {
    p_business_id: businessId,
    p_template: template,
    p_recipient: recipient,
    p_data: payload,
    p_user_id: user.id,
  })
  if (queueError) {
    console.error('Transactional email queue RPC failed:', queueError.message)
    return json({ error: 'Unable to queue transactional email' }, 503, headers)
  }
  if (!eventId) return json({ error: 'Transactional email template is not active' }, 503, headers)

  return json({ queued: true, event_id: eventId }, 200, headers)
})
