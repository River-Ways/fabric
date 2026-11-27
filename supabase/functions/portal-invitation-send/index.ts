import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'https://www.avenize.riverwayse.com',
])

function corsHeaders(origin: string | null): Record<string, string> {
  return {
    ...(origin && ALLOWED_ORIGINS.has(origin) ? { 'Access-Control-Allow-Origin': origin } : {}),
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Vary': 'Origin',
  }
}

function json(body: unknown, status = 200, origin: string | null = null) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), 'Content-Type': 'application/json' },
  })
}

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin')

  if (origin && !ALLOWED_ORIGINS.has(origin)) {
    return json({ error: 'Origin not allowed' }, 403, null)
  }
  if (req.method === 'OPTIONS') {
    if (!origin) return new Response(null, { status: 400 })
    return new Response(null, { status: 204, headers: corsHeaders(origin) })
  }
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, origin)

  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const resend = Deno.env.get('RESEND_API_KEY')
  if (!url || !key) return json({ error: 'Service is not configured' }, 503, origin)
  if (!resend) return json({ error: 'Transactional email is not configured' }, 503, origin)

  const authorization = req.headers.get('Authorization') || ''
  const match = /^Bearer\s+(.+)$/i.exec(authorization)
  if (!match) return json({ error: 'Unauthorized' }, 401, origin)

  const admin = createClient(url, key)
  const { data: { user }, error: authError } = await admin.auth.getUser(match[1])
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, origin)

  const parsedBody = await parseStrictJsonObject(req)
  if (!parsedBody.ok) return json({ error: parsedBody.error }, parsedBody.status, origin)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['invitation_id']).length) {
    return json({ error: 'Unknown request fields' }, 400, origin)
  }
  if (typeof body.invitation_id !== 'string' || !body.invitation_id.trim() || body.invitation_id.length > 200) {
    return json({ error: 'invitation_id is required' }, 400, origin)
  }

  const configuredAppUrl = (Deno.env.get('APP_URL') || 'https://app.avenize.com').replace(/\/+$/, '')
  let baseUrl: string
  try {
    const parsedUrl = new URL(configuredAppUrl)
    const allowedHosts = new Set([
      'avenize.com', 'www.avenize.com', 'app.avenize.com',
      'avenize.riverwayse.com', 'www.avenize.riverwayse.com',
    ])
    if (parsedUrl.protocol !== 'https:' || !allowedHosts.has(parsedUrl.hostname) ||
        parsedUrl.username || parsedUrl.password || parsedUrl.pathname !== '/' ||
        parsedUrl.search || parsedUrl.hash) {
      throw new Error('invalid app URL')
    }
    baseUrl = parsedUrl.origin
  } catch {
    return json({ error: 'Invitation delivery is not configured safely' }, 503, origin)
  }

  const invitationId = body.invitation_id.trim()
  const { data: invitation, error: invitationError } = await admin
    .from('portal_invitations')
    .select('id,business_id,email,name,token,status,expires_at')
    .eq('id', invitationId)
    .maybeSingle()

  if (invitationError) {
    console.error('portal invitation lookup failed', invitationError)
    return json({ error: 'Invitation lookup failed' }, 500, origin)
  }
  if (!invitation) return json({ error: 'Invitation not found' }, 404, origin)

  // Managers can manage staff in the core permission matrix. Team leads and
  // staff cannot send business portal invitations.
  const { data: memberships, error: membershipError } = await admin
    .from('staff')
    .select('role')
    .eq('business_id', invitation.business_id)
    .eq('user_id', user.id)
    .eq('active', true)
    .eq('is_active', true)
    .limit(2)

  if (membershipError) {
    console.error('portal invitation membership lookup failed', membershipError)
    return json({ error: 'Authorization check failed' }, 500, origin)
  }
  const authorized = (memberships || []).some((membership: { role?: string }) =>
    ['owner', 'admin', 'manager'].includes(membership.role || '')
  )
  if (!authorized) return json({ error: 'Invitation not found' }, 404, origin)

  if (invitation.status === 'accepted') return json({ error: 'Invitation already accepted' }, 409, origin)
  if (invitation.expires_at && new Date(invitation.expires_at).getTime() < Date.now()) {
    return json({ error: 'Invitation has expired' }, 409, origin)
  }
  if (typeof invitation.token !== 'string' || invitation.token.length < 32) {
    return json({ error: 'Invitation token is invalid' }, 409, origin)
  }

  const from = Deno.env.get('EMAIL_FROM') || 'Avenize <notifications@avenize.app>'
  const link = `${baseUrl}/portal/invite/${encodeURIComponent(invitation.token)}`
  const name = String(invitation.name || 'there')
  const safeName = name.replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[char] || char))
  const subject = 'You have been invited to access a client portal'
  const html = `<p>Hello ${safeName},</p><p>You have been invited to access your client portal.</p><p><a href="${link}">Open your portal invitation</a></p><p>This invitation expires at ${invitation.expires_at || 'the stated expiry time'}.</p>`

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${resend}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      from,
      to: [invitation.email],
      subject,
      html,
      text: `Hello ${name},\n\nOpen your portal invitation: ${link}\n\nThis invitation expires at ${invitation.expires_at || 'the stated expiry time'}.`,
    }),
  })
  const providerBody = await response.json().catch(() => null)
  if (!response.ok || !providerBody?.id) {
    return json({ error: 'Email provider rejected the invitation' }, 502, origin)
  }

  const { error: logError } = await admin.from('email_events').insert({
    business_id: invitation.business_id,
    recipient: invitation.email,
    template: 'portal_invitation',
    subject,
    // Do not store the bearer invitation token in the email audit payload.
    payload: { name, expires_at: invitation.expires_at },
    status: 'sent',
    provider_message_id: providerBody.id,
    provider: 'resend',
    created_at: new Date().toISOString(),
  })
  if (logError) console.error('email audit log failed', logError)

  return json({ success: true, provider_message_id: providerBody.id }, 200, origin)
})
