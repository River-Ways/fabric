import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const MAX_BODY_BYTES = 20 * 1024
const MAX_NAME = 120
const MAX_EMAIL = 254
const MAX_TITLE = 180
const MAX_DESCRIPTION = 12000
const MAX_STEPS = 6000
const ALLOWED_ORIGINS = new Set(['https://avenize.com', 'https://www.avenize.com', 'https://app.avenize.com'])

const json = (body: unknown, status = 200, origin = '') => new Response(JSON.stringify(body), {
  status,
  headers: {
    'Content-Type': 'application/json',
    'Cache-Control': 'no-store',
    'Vary': 'Origin',
    ...(origin ? { 'Access-Control-Allow-Origin': origin, 'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info', 'Access-Control-Allow-Methods': 'POST, OPTIONS' } : {}),
  },
})

const clean = (value: unknown, max: number) => typeof value === 'string'
  ? value.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').trim().slice(0, max)
  : ''

async function readBody(req: Request): Promise<string | null> {
  const reader = req.body?.getReader()
  if (!reader) return null
  const chunks: Uint8Array[] = []
  let total = 0
  while (true) {
    const { done, value } = await reader.read()
    if (done) break
    total += value.byteLength
    if (total > MAX_BODY_BYTES) { await reader.cancel(); return null }
    chunks.push(value)
  }
  const bytes = new Uint8Array(total)
  let offset = 0
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength }
  return new TextDecoder().decode(bytes)
}

async function hashIdentifier(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('')
}

serve(async (req) => {
  const origin = req.headers.get('origin') ?? ''
  const corsOrigin = ALLOWED_ORIGINS.has(origin) ? origin : ''
  if (req.method === 'OPTIONS') return new Response('ok', { status: 204, headers: {
    ...(corsOrigin ? { 'Access-Control-Allow-Origin': corsOrigin } : {}),
    'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Vary': 'Origin',
  } })
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405, corsOrigin)
  if (!corsOrigin) return json({ error: 'Origin not allowed' }, 403)
  const length = Number(req.headers.get('content-length') ?? 0)
  if (Number.isFinite(length) && length > MAX_BODY_BYTES) return json({ error: 'Request too large' }, 413, corsOrigin)
  const raw = await readBody(req)
  if (raw === null) return json({ error: 'Request too large or missing body' }, 413, corsOrigin)

  let body: Record<string, unknown>
  try {
    const parsed = JSON.parse(raw)
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return json({ error: 'Invalid request' }, 400, corsOrigin)
    body = parsed as Record<string, unknown>
  } catch { return json({ error: 'Invalid JSON' }, 400, corsOrigin) }

  // Honeypot: return the same success shape without storing automated submissions.
  if (clean(body.company_website, 300)) return json({ receipt_id: crypto.randomUUID() }, 202, corsOrigin)

  const reporterName = clean(body.reporter_name, MAX_NAME)
  const reporterEmail = clean(body.reporter_email, MAX_EMAIL).toLowerCase()
  const category = clean(body.category, 40)
  const title = clean(body.title, MAX_TITLE)
  const description = clean(body.description, MAX_DESCRIPTION)
  const affectedUrl = clean(body.affected_url, 2048)
  const reproductionSteps = clean(body.reproduction_steps, MAX_STEPS)
  if (!reporterName || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(reporterEmail)
    || !['account_security','data_exposure','authorization','availability','other'].includes(category)
    || title.length < 8 || description.length < 30) {
    return json({ error: 'Please check the required fields and try again.' }, 400, corsOrigin)
  }
  if (affectedUrl) {
    try { const parsed = new URL(affectedUrl); if (!['https:','http:'].includes(parsed.protocol)) throw new Error('scheme') }
    catch { return json({ error: 'Affected URL must be a valid HTTP or HTTPS URL.' }, 400, corsOrigin) }
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !serviceKey) return json({ error: 'Reporting is temporarily unavailable.' }, 503, corsOrigin)
  const supabase = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } })
  const clientIp = req.headers.get('cf-connecting-ip')
  if (!clientIp) return json({ error: 'Reporting is temporarily unavailable.' }, 503, corsOrigin)
  const identifier = await hashIdentifier(clientIp)
  const emailIdentifier = await hashIdentifier(reporterEmail)
  const [ipLimit, emailLimit] = await Promise.all([
    supabase.rpc('check_edge_rate_limit', {
      p_identifier: identifier,
      p_action: 'security_report_submit_ip',
      p_max_attempts: 3,
      p_window_seconds: 3600,
    }),
    supabase.rpc('check_edge_rate_limit', {
      p_identifier: emailIdentifier,
      p_action: 'security_report_submit_email',
      p_max_attempts: 3,
      p_window_seconds: 3600,
    }),
  ])
  if (ipLimit.error || emailLimit.error) {
    console.error('Security report rate limiter unavailable')
    return json({ error: 'Reporting is temporarily unavailable.' }, 503, corsOrigin)
  }
  if (ipLimit.data !== true || emailLimit.data !== true) {
    return json({ error: 'Please wait before submitting another report.' }, 429, corsOrigin)
  }

  const { data, error } = await supabase.from('riverways_security_reports').insert({
    reporter_name: reporterName,
    reporter_email: reporterEmail,
    category,
    title,
    description,
    affected_url: affectedUrl || null,
    reproduction_steps: reproductionSteps || null,
  }).select('id').single()
  if (error || !data?.id) {
    console.error('Security report persistence failed')
    return json({ error: 'Your report could not be saved. Please try again later.' }, 503, corsOrigin)
  }

  // Reuse Avenize's existing in-app notification rail. Never include report
  // contents or reporter identity in the notification payload.
  const { data: recipients, error: recipientError } = await supabase
    .from('riverways_platform_role_grants')
    .select('user_id')
    .in('role_key', ['platform_owner', 'security_admin'])
    .is('revoked_at', null)
  let notificationState: 'pending' | 'sent' | 'failed' = 'pending'
  if (!recipientError && recipients?.length) {
    const uniqueRecipients = [...new Set(recipients.map((row: { user_id: string }) => row.user_id))]
    const deliveries = await Promise.all(uniqueRecipients.map((userId: string) =>
      supabase.rpc('send_notification', {
        p_user_id: userId,
        p_type: 'system',
        p_title: 'New confidential security report',
        p_body: 'A vulnerability report is waiting in the restricted River Ways security queue.',
        p_data: { report_id: data.id, action_url: '/riverways-admin?tab=security' },
        p_priority: 'high',
      })
    ))
    notificationState = deliveries.every(delivery => !delivery.error) ? 'sent' : 'failed'
  } else if (recipientError) {
    console.error('Security report recipient lookup failed')
    notificationState = 'failed'
  } else {
    console.error('No active security report recipients are provisioned')
  }
  const { error: notificationUpdateError } = await supabase
    .from('riverways_security_reports')
    .update({ notification_state: notificationState, notified_at: notificationState === 'sent' ? new Date().toISOString() : null })
    .eq('id', data.id)
  if (notificationUpdateError) console.error('Security report notification state update failed')

  return json({ receipt_id: data.id }, 202, corsOrigin)
})
