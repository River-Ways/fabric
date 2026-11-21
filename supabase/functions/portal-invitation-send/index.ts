import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { getCorsHeaders } from '../_shared/security.ts'

const json = (body: unknown, status: number, cors: Record<string, string>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })

const sha256Hex = async (value: string): Promise<string> => {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('')
}

const HTML_ESCAPES: Record<string, string> = {
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;',
}
const safeName = (value: string) =>
  value.replace(/[&<>"']/g, char => HTML_ESCAPES[char] ?? char)

Deno.serve(async (req) => {
  const cors = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const resendKey = Deno.env.get('RESEND_API_KEY')
  if (!supabaseUrl || !serviceKey) return json({ error: 'Service is not configured' }, 503, cors)

  const authorization = req.headers.get('Authorization') || ''
  const accessToken = authorization.replace(/^Bearer\s+/i, '')
  if (!accessToken) return json({ error: 'Unauthorized' }, 401, cors)

  const admin = createClient(supabaseUrl, serviceKey)
  const { data: { user }, error: authError } = await admin.auth.getUser(accessToken)
  if (authError || !user) return json({ error: 'Unauthorized' }, 401, cors)

  const parsed = await parseStrictJsonObject(req, 4096)
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status, cors)
  const body = parsed.value
  if (rejectUnknownFields(body, ['invitation_id']).length) {
    return json({ error: 'Unknown request fields' }, 400, cors)
  }
  if (typeof body.invitation_id !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.invitation_id)) {
    return json({ error: 'A valid invitation_id is required' }, 400, cors)
  }

  // The SPA currently has no /portal/invite/:token acceptance page. Fail closed:
  // never email bearer links until that page and its session exchange are deployed.
  if (Deno.env.get('PORTAL_INVITE_ACCEPTANCE_ENABLED') !== 'true') {
    return json({ error: 'Client portal invitation acceptance is not enabled yet' }, 503, cors)
  }
  if (!resendKey) return json({ error: 'Transactional email is not configured' }, 503, cors)

  const ip = req.headers.get('cf-connecting-ip')?.trim()
  if (!ip) return json({ error: 'Trusted client IP is unavailable' }, 503, cors)
  const ipHash = await sha256Hex(ip)

  const ipLimit = await admin.rpc('check_edge_rate_limit', {
    p_identifier: `portal-invite-send-ip:${ipHash}`,
    p_action: 'portal_invitation_send_ip',
    p_max_attempts: 5,
    p_window_seconds: 300,
  })
  if (ipLimit.error) return json({ error: 'Invitation rate limit is unavailable' }, 503, cors)
  if (ipLimit.data !== true) return json({ error: 'Too many invitation requests' }, 429, cors)

  const userLimit = await admin.rpc('check_edge_rate_limit', {
    p_identifier: `portal-invite-send-user:${user.id}`,
    p_action: 'portal_invitation_send_user',
    p_max_attempts: 10,
    p_window_seconds: 3600,
  })
  if (userLimit.error) return json({ error: 'Invitation rate limit is unavailable' }, 503, cors)
  if (userLimit.data !== true) return json({ error: 'Too many invitation requests' }, 429, cors)

  const configuredAppUrl = (Deno.env.get('APP_URL') || 'https://app.avenize.com').replace(/\/+$/, '')
  let baseUrl: string
  try {
    const parsedUrl = new URL(configuredAppUrl)
    const allowedHosts = new Set([
      'avenize.com',
      'www.avenize.com',
      'app.avenize.com',
      'avenize.riverwayse.com',
      'www.avenize.riverwayse.com',
    ])
    if (parsedUrl.protocol !== 'https:' || !allowedHosts.has(parsedUrl.hostname) ||
        parsedUrl.username || parsedUrl.password || parsedUrl.port) throw new Error('invalid app URL')
    baseUrl = parsedUrl.origin
  } catch {
    return json({ error: 'Invitation delivery is not configured safely' }, 503, cors)
  }

  const { data: invitation, error: invitationError } = await admin
    .from('portal_invitations')
    .select('id,business_id,email,name,token,status,expires_at')
    .eq('id', body.invitation_id)
    .maybeSingle()
  if (invitationError || !invitation) return json({ error: 'Invitation not found' }, 404, cors)
  if (invitation.status !== 'pending') return json({ error: 'Invitation is not pending' }, 409, cors)
  if (!invitation.expires_at || new Date(invitation.expires_at).getTime() <= Date.now()) {
    return json({ error: 'Invitation has expired' }, 409, cors)
  }

  const { data: member, error: memberError } = await admin
    .from('staff')
    .select('id,role,is_active,active')
    .eq('business_id', invitation.business_id)
    .eq('user_id', user.id)
    .maybeSingle()
  const active = member?.is_active ?? member?.active ?? false
  if (memberError || !member || !active || !['owner', 'admin', 'manager'].includes(member.role)) {
    return json({ error: 'Not authorized' }, 403, cors)
  }

  const from = Deno.env.get('EMAIL_FROM') || 'Avenize <notifications@avenize.app>'
  const link = `${baseUrl}/portal/invite/${invitation.token}`
  const name = String(invitation.name || 'there').slice(0, 120)
  const subject = 'You have been invited to access a client portal'
  const html = `<p>Hello ${safeName(name)},</p><p>You have been invited to access your client portal.</p><p><a href="${link}">Open your portal invitation</a></p><p>This invitation expires at ${safeName(invitation.expires_at)}.</p>`

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${resendKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      from,
      to: [invitation.email],
      subject,
      html,
      text: `Hello ${name},\n\nOpen your portal invitation: ${link}\n\nThis invitation expires at ${invitation.expires_at}.`,
    }),
  })
  const providerResult = await response.json().catch(() => null)
  if (!response.ok || !providerResult?.id) {
    return json({ error: 'Email provider rejected the invitation' }, 502, cors)
  }

  const { error: logError } = await admin.from('email_events').insert({
    business_id: invitation.business_id,
    recipient: invitation.email,
    template: 'portal_invitation',
    subject,
    // Never duplicate the bearer token in the email audit log.
    payload: { name, invitation_id: invitation.id, expires_at: invitation.expires_at, delivery_origin: baseUrl },
    status: 'sent',
    provider_message_id: providerResult.id,
    provider: 'resend',
    created_at: new Date().toISOString(),
  })
  if (logError) console.error('portal invitation email audit log failed')

  return json({ success: true }, 200, cors)
})
