import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { hasValidSecretHeader } from '../_shared/request-secret.ts'

type Incident = {
  id: string
  severity: string
  title: string
  summary: string | null
  opened_at: string
  status: string
  paged_at: string | null
}

type Contact = {
  id: string
  name: string
  email: string | null
  phone: string | null
  channel: 'email' | 'sms' | 'both'
}

const PAGE_LEASE_MS = 10 * 60 * 1000
const DELIVERY_TIMEOUT_MS = 12_000

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[char] || char)
}

async function fetchWithTimeout(url: string, init: RequestInit): Promise<Response> {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), DELIVERY_TIMEOUT_MS)
  try {
    return await fetch(url, { ...init, signal: controller.signal })
  } finally {
    clearTimeout(timer)
  }
}

async function sendEmail(
  incident: Incident,
  contact: Contact,
  apiKey: string | undefined,
  from: string,
  appUrl: string,
): Promise<{ ok: boolean; error?: string }> {
  if (!contact.email) return { ok: false, error: 'on-call email is missing' }
  if (!apiKey) return { ok: false, error: 'Resend is not configured' }
  const title = escapeHtml(incident.title)
  const safeSubject = incident.title.replace(/[\\r\\n]/g, ' ').slice(0, 120)
  const summary = escapeHtml(incident.summary || 'No incident summary supplied.')
  const link = `${appUrl}/riverways-admin`
  try {
    const response = await fetchWithTimeout('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        from,
        to: [contact.email],
        subject: `Avenize P1 incident: ${safeSubject}`,
        html: `<h2>Avenize critical platform incident</h2><p><strong>${title}</strong></p><p>${summary}</p><p>Incident: ${incident.id}</p><p>Opened: ${incident.opened_at}</p><p><a href="${link}">Open Riverways Operations</a></p>`,
        text: `Avenize critical platform incident\n\n${incident.title}\n${incident.summary || 'No incident summary supplied.'}\n\nIncident: ${incident.id}\nOpened: ${incident.opened_at}\nOperations: ${link}`,
      }),
    })
    if (!response.ok) return { ok: false, error: `Resend HTTP ${response.status}` }
    const data = await response.json().catch(() => null)
    return data?.id ? { ok: true } : { ok: false, error: 'Resend returned no message id' }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'Resend request failed' }
  }
}

async function sendSms(
  incident: Incident,
  contact: Contact,
  apiKey: string | undefined,
  senderId: string | undefined,
): Promise<{ ok: boolean; error?: string }> {
  if (!contact.phone || !/^\+?[1-9]\d{7,14}$/.test(contact.phone.trim())) {
    return { ok: false, error: 'on-call phone must be a valid international number' }
  }
  if (!apiKey || !senderId) return { ok: false, error: 'Termii is not configured' }
  const to = contact.phone.replace(/^\+/, '')
  const sms = `Avenize P1: ${incident.title}. ${incident.summary || 'Critical platform incident.'} Incident ${incident.id}`.slice(0, 500)
  try {
    const response = await fetchWithTimeout('https://api.ng.termii.com/api/sms/send', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        api_key: apiKey,
        to,
        from: senderId,
        sms,
        type: 'plain',
        channel: 'generic',
      }),
    })
    if (!response.ok) return { ok: false, error: `Termii HTTP ${response.status}` }
    const data = await response.json().catch(() => null)
    return data?.message_id || data?.code === 'ok'
      ? { ok: true }
      : { ok: false, error: 'Termii returned no delivery acknowledgement' }
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : 'Termii request failed' }
  }
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204 })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const cronSecret = Deno.env.get('PLATFORM_HEALTH_CRON_SECRET') || Deno.env.get('PLATFORM_PAGER_CRON_SECRET')
  if (!supabaseUrl || !serviceKey || !hasValidSecretHeader(req.headers, 'x-cron-secret', cronSecret)) {
    return json({ error: 'Unauthorized or pager is not configured' }, 401)
  }

  const admin = createClient(supabaseUrl, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } })
  const resendKey = Deno.env.get('RESEND_API_KEY')
  const emailFrom = Deno.env.get('EMAIL_FROM') || 'Avenize <notifications@avenize.app>'
  const termiiKey = Deno.env.get('TERMII_API_KEY')
  const termiiSender = Deno.env.get('TERMII_SENDER_ID')
  const appUrl = (Deno.env.get('APP_URL') || 'https://app.avenize.com').replace(/\/+$/, '')

  async function reportPagerFailure(detail: string): Promise<void> {
    const { error } = await admin.rpc('log_platform_error', {
      p_source: 'automation',
      p_severity: 'error',
      p_message: 'Platform on-call paging failed',
      p_source_detail: `platform-pager.${detail}`,
      p_business_id: null,
      p_stack: null,
      p_client_event_id: crypto.randomUUID(),
    })
    if (error) console.error('pager failure ingest failed', error.code || 'unknown')
  }

  const { data: incidents, error: incidentError } = await admin
    .from('platform_incidents')
    .select('id,severity,title,summary,opened_at,status,paged_at')
    .eq('severity', 'critical')
    .in('status', ['open', 'investigating'])
    .is('paged_at', null)
    .order('opened_at', { ascending: true })
    .limit(25)
  if (incidentError) {
    await reportPagerFailure('incident-read')
    return json({ error: 'Could not read critical incidents' }, 503)
  }
  if (!incidents?.length) return json({ processed: 0, paged: 0, failed: 0 })

  const { data: contacts, error: contactError } = await admin
    .from('platform_oncall_contacts')
    .select('id,name,email,phone,channel')
    .eq('is_active', true)
  if (contactError || !contacts?.length) {
    await reportPagerFailure('oncall-contacts')
    return json({ error: 'No active on-call contacts are configured' }, 503)
  }

  let paged = 0
  let failed = 0
  let skipped = 0

  for (const incident of incidents as Incident[]) {
    const leaseCutoff = new Date(Date.now() - PAGE_LEASE_MS).toISOString()
    const { data: claim, error: claimError } = await admin
      .from('platform_incidents')
      .update({ paging_started_at: new Date().toISOString() })
      .eq('id', incident.id)
      .is('paged_at', null)
      .or(`paging_started_at.is.null,paging_started_at.lt.${leaseCutoff}`)
      .select('id')
      .maybeSingle()
    if (claimError) { await reportPagerFailure('incident-claim'); failed++; continue }
    if (!claim) { skipped++; continue }

    const { data: priorPages, error: pageReadError } = await admin
      .from('platform_pages')
      .select('contact_id,channel,delivery_status')
      .eq('incident_id', incident.id)
      .eq('delivery_status', 'sent')
    if (pageReadError) {
      await admin.from('platform_incidents').update({ paging_started_at: null }).eq('id', incident.id)
      await reportPagerFailure('delivery-history-read')
      failed++
      continue
    }

    let expected = 0
    let delivered = 0
    for (const contact of contacts as Contact[]) {
      const channels = contact.channel === 'both' ? ['email', 'sms'] : [contact.channel]
      for (const channel of channels) {
        if (channel !== 'email' && channel !== 'sms') continue
        expected++
        const alreadySent = (priorPages || []).some((page) =>
          page.contact_id === contact.id && page.channel === channel && page.delivery_status === 'sent')
        if (alreadySent) { delivered++; continue }

        const recipient = channel === 'email' ? (contact.email || '(missing email)') : (contact.phone || '(missing phone)')
        const result = channel === 'email'
          ? await sendEmail(incident, contact, resendKey, emailFrom, appUrl)
          : await sendSms(incident, contact, termiiKey, termiiSender)

        const { error: auditError } = await admin.from('platform_pages').insert({
          incident_id: incident.id,
          contact_id: contact.id,
          channel,
          recipient,
          delivery_status: result.ok ? 'sent' : 'failed',
          error: result.ok ? null : (result.error || 'delivery failed').slice(0, 500),
        })
        if (auditError) {
          await reportPagerFailure('page-audit-write')
          failed++
          continue
        }
        if (result.ok) delivered++
        else {
          failed++
          await reportPagerFailure(`${channel}-delivery`)
        }
      }
    }

    if (expected > 0 && delivered === expected) {
      const { error: markError } = await admin.from('platform_incidents')
        .update({ paged_at: new Date().toISOString(), paging_started_at: null })
        .eq('id', incident.id)
        .is('paged_at', null)
      if (markError) { await reportPagerFailure('mark-paged'); failed++ }
      else paged++
    } else {
      await admin.from('platform_incidents').update({ paging_started_at: null }).eq('id', incident.id)
    }
  }

  return json({ processed: incidents.length, paged, failed, skipped })
})
