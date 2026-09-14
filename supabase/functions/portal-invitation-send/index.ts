import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const json = (body: unknown, status = 200, headers: Record<string, string> = {}) => new Response(JSON.stringify(body), {
  status,
  headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
})

const escapeHtml = (value: string) => value
  .replaceAll('&', '&amp;')
  .replaceAll('<', '&lt;')
  .replaceAll('>', '&gt;')
  .replaceAll('"', '&quot;')
  .replaceAll("'", '&#39;')

Deno.serve(async (req) => {
  const cors = getCorsHeaders(req)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (!isAllowedOrigin(req)) return json({ error: 'Origin not allowed' }, 403, cors)
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const resend = Deno.env.get('RESEND_API_KEY')
  if (!url || !key) return json({ error: 'Server configuration incomplete' }, 500, cors)
  if (!resend) return json({ error: 'Transactional email is not configured' }, 503, cors)

  const auth = req.headers.get('Authorization') || ''
  const token = auth.replace(/^Bearer\s+/i, '')
  if (!token) return json({ error: 'Unauthorized' }, 401, cors)

  const admin = createClient(url, key)
  const { data: { user }, error: ae } = await admin.auth.getUser(token)
  if (ae || !user) return json({ error: 'Unauthorized' }, 401, cors)

  const body = await req.json().catch(() => null)
  const invitationId = String(body?.invitation_id || '').trim()
  const requestedBaseUrl = String(body?.base_url || '').trim().replace(/\/$/, '')
  if (!invitationId || !requestedBaseUrl) return json({ error: 'invitation_id and base_url are required' }, 400, cors)

  const allowedPortalOrigins = new Set([
    'https://avenize.riverwayse.com',
    'https://www.avenize.riverwayse.com',
    'https://app.avenize.com',
    'https://avenize.com',
    'https://www.avenize.com',
  ])
  let baseUrl: URL
  try {
    baseUrl = new URL(requestedBaseUrl)
  } catch {
    return json({ error: 'Invalid portal base URL' }, 400, cors)
  }
  if (baseUrl.protocol !== 'https:' || !allowedPortalOrigins.has(baseUrl.origin)) {
    return json({ error: 'Portal base URL is not allowed' }, 400, cors)
  }

  const { data: inv } = await admin.from('portal_invitations').select('id,business_id,email,name,token,status,expires_at').eq('id', invitationId).maybeSingle()
  if (!inv) return json({ error: 'Invitation not found' }, 404, cors)

  const { data: member } = await admin.from('staff').select('id').eq('business_id', inv.business_id).eq('user_id', user.id).eq('is_active', true).limit(1)
  if (!member?.length) return json({ error: 'Not authorized' }, 403, cors)
  if (inv.status === 'accepted') return json({ error: 'Invitation already accepted' }, 409, cors)
  if (inv.expires_at && new Date(inv.expires_at).getTime() < Date.now()) return json({ error: 'Invitation has expired' }, 409, cors)

  const from = Deno.env.get('EMAIL_FROM') || 'Avenize <notifications@avenize.app>'
  const safeName = escapeHtml(String(inv.name || 'there').slice(0, 200))
  const safeExpiry = escapeHtml(String(inv.expires_at || 'the stated expiry time').slice(0, 120))
  const link = `${baseUrl.origin}/portal/invite/${encodeURIComponent(inv.token)}`
  const subject = 'You have been invited to a client portal'
  const html = `<p>Hello ${safeName},</p><p>You have been invited to access your client portal.</p><p><a href="${link}">Open your portal invitation</a></p><p>This invitation expires at ${safeExpiry}.</p>`
  const r = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${resend}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from, to: [inv.email], subject, html, text: `Hello ${String(inv.name || 'there').slice(0, 200)},\n\nOpen your portal invitation: ${link}\n\nThis invitation expires at ${String(inv.expires_at || 'the stated expiry time').slice(0, 120)}.` }),
    signal: AbortSignal.timeout(10_000),
  })
  const rb = await r.json().catch(() => null)
  if (!r.ok || !rb?.id) return json({ error: 'Email provider rejected the invitation' }, 502, cors)

  const { error: logError } = await admin.from('email_events').insert({
    business_id: inv.business_id,
    recipient: inv.email,
    template: 'portal_invitation',
    subject,
    payload: { name: String(inv.name || 'there').slice(0, 200), url: link, expires_at: inv.expires_at },
    status: 'sent',
    provider_message_id: rb.id,
    provider: 'resend',
    created_at: new Date().toISOString(),
  })
  if (logError) console.error('email audit log failed')
  return json({ success: true, provider_message_id: rb.id }, 200, cors)
})
