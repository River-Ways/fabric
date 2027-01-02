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

type Page = {
  id: string
  contact_id: string | null
  channel: string
  delivery_status: string | null
  email_event_id: string | null
}

const PAGE_LEASE_MS = 10 * 60 * 1000
const EMAIL_PENDING_MAX_MS = 10 * 60 * 1000
const DELIVERY_TIMEOUT_MS = 12_000

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })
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
      body: JSON.stringify({ api_key: apiKey, to, from: senderId, sms, type: 'plain', channel: 'generic' }),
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
  let pending = 0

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
      .select('id,contact_id,channel,delivery_status,email_event_id')
      .eq('incident_id', incident.id)
      .order('sent_at', { ascending: false })
    if (pageReadError) {
      await admin.from('platform_incidents').update({ paging_started_at: null }).eq('id', incident.id)
      await reportPagerFailure('delivery-history-read')
      failed++
      continue
    }

    let expected = 0
    let delivered = 0
    let incidentFailed = false
    for (const contact of contacts as Contact[]) {
      const channels = contact.channel === 'both' ? ['email', 'sms'] : [contact.channel]
      for (const channel of channels) {
        if (channel !== 'email' && channel !== 'sms') continue
        expected++
        const prior = (priorPages || []).find((page: Page) =>
          page.contact_id === contact.id && page.channel === channel
          && (page.delivery_status === 'sent' || page.delivery_status === 'queued'))
        if (prior?.delivery_status === 'sent') { delivered++; continue }

        if (channel === 'email' && prior?.delivery_status === 'queued') {
          let emailEventId = prior.email_event_id
          if (!emailEventId) {
            const { data: recovered } = await admin.from('email_events')
              .select('id,status,error,created_at')
              .eq('template', 'notification_alert')
              .eq('recipient', contact.email || '')
              .contains('payload', { platform_page_id: prior.id })
              .maybeSingle()
            emailEventId = recovered?.id || null
            if (emailEventId) await admin.from('platform_pages')
              .update({ email_event_id: emailEventId }).eq('id', prior.id)
          }
          if (!emailEventId) {
            await reportPagerFailure('email-event-missing')
            incidentFailed = true
            failed++
            continue
          }
          const { data: event, error: eventError } = await admin.from('email_events')
            .select('status,error,created_at')
            .eq('id', emailEventId)
            .maybeSingle()
          if (eventError || !event) {
            await reportPagerFailure('email-event-read')
            incidentFailed = true
            failed++
            continue
          }
          if (event.status === 'sent' || event.status === 'delivered') {
            await admin.from('platform_pages').update({
              delivery_status: 'sent', sent_at: new Date().toISOString(), error: null,
            }).eq('id', prior.id)
            delivered++
            continue
          }
          const age = Date.now() - new Date(event.created_at).getTime()
          if (event.status === 'queued' && age < EMAIL_PENDING_MAX_MS) {
            pending++
            continue
          }
          await admin.from('platform_pages').update({
            delivery_status: 'failed',
            error: (event.error || `email service status: ${event.status}`).slice(0, 500),
          }).eq('id', prior.id)
          await reportPagerFailure('email-service-delivery')
          incidentFailed = true
          failed++
          continue
        }

        if (channel === 'email') {
          if (!contact.email) {
            await reportPagerFailure('oncall-email-missing')
            incidentFailed = true
            failed++
            continue
          }
          const { data: page, error: pageInsertError } = await admin.from('platform_pages').insert({
            incident_id: incident.id,
            contact_id: contact.id,
            channel: 'email',
            recipient: contact.email,
            delivery_status: 'queued',
            error: null,
          }).select('id').single()
          if (pageInsertError || !page) {
            await reportPagerFailure('email-page-audit')
            incidentFailed = true
            failed++
            continue
          }
          const { data: emailEventId, error: queueError } = await admin.rpc('queue_email', {
            p_business_id: null,
            p_template: 'notification_alert',
            p_recipient: contact.email,
            p_data: {
              title: `Avenize P1 incident: ${incident.title.slice(0, 120)}`,
              message: `${incident.summary || 'Critical platform incident.'}\nIncident: ${incident.id}\nOpened: ${incident.opened_at}`,
              action_url: `${appUrl}/riverways-admin`,
              action_text: 'Open Riverways Operations',
              incident_id: incident.id,
              platform_page_id: page.id,
            },
            p_user_id: null,
          })
          if (queueError || !emailEventId) {
            await admin.from('platform_pages').update({
              delivery_status: 'failed',
              error: (queueError?.message || 'email queue returned no event id').slice(0, 500),
            }).eq('id', page.id)
            await reportPagerFailure('email-queue')
            incidentFailed = true
            failed++
            continue
          }
          const { error: linkError } = await admin.from('platform_pages')
            .update({ email_event_id: emailEventId }).eq('id', page.id)
          if (linkError) {
            await reportPagerFailure('email-event-link')
            incidentFailed = true
            failed++
            continue
          }
          pending++
          continue
        }

        const recipient = contact.phone || '(missing phone)'
        const result = await sendSms(incident, contact, termiiKey, termiiSender)
        const { error: auditError } = await admin.from('platform_pages').insert({
          incident_id: incident.id,
          contact_id: contact.id,
          channel: 'sms',
          recipient,
          delivery_status: result.ok ? 'sent' : 'failed',
          error: result.ok ? null : (result.error || 'delivery failed').slice(0, 500),
        })
        if (auditError) {
          await reportPagerFailure('sms-page-audit')
          incidentFailed = true
          failed++
          continue
        }
        if (result.ok) delivered++
        else {
          incidentFailed = true
          failed++
          await reportPagerFailure('sms-delivery')
        }
      }
    }

    if (expected > 0 && delivered === expected && !incidentFailed) {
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

  return json({ processed: incidents.length, paged, pending, failed, skipped })
})
