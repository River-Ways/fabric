// email-service — the ONE transactional email service.
//
// Actions:
//   send    { emailEventId }  — deliver one queued email_events row
//   process { limit? }        — drain the queue (cron-invoked)
//
// Callers: the email_events fanout trigger (service key), a cron secret, or a
// platform admin. EMAIL_TRANSPORT=stalwart routes through the private Avenize
// SMTP gateway; Resend remains available during the controlled migration.
// Business sending domains (business_email_domains, verified) override From.
//
// Env: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, EMAIL_TRANSPORT,
//      AVENIZE_MAIL_GATEWAY_URL, AVENIZE_MAIL_GATEWAY_TOKEN, RESEND_API_KEY,
//      EMAIL_FROM, EMAIL_SERVICE_CRON_SECRET.

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { renderEmail } from '../_shared/emailRender.ts'
import { getCorsHeaders } from '../_shared/security.ts'

const RESEND_TIMEOUT_MS = 10000

function json(body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })
}

async function fetchWithTimeout(input: RequestInfo | URL, init: RequestInit = {}, timeoutMs = RESEND_TIMEOUT_MS): Promise<Response> {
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

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const resendKey = Deno.env.get('RESEND_API_KEY')
  const transport = Deno.env.get('EMAIL_TRANSPORT') || 'resend'
  const mailGatewayUrl = Deno.env.get('AVENIZE_MAIL_GATEWAY_URL')
  const mailGatewayToken = Deno.env.get('AVENIZE_MAIL_GATEWAY_TOKEN')
  const cfAccessClientId = Deno.env.get('CF_ACCESS_CLIENT_ID')
  const cfAccessClientSecret = Deno.env.get('CF_ACCESS_CLIENT_SECRET')
  const defaultFrom = Deno.env.get('EMAIL_FROM') || 'Avenize <notifications@avenize.app>'
  const cronSecret = Deno.env.get('EMAIL_SERVICE_CRON_SECRET')

  const authHeader = req.headers.get('Authorization') || ''
  const bearer = authHeader.replace(/^Bearer\s+/i, '')
  const isService = bearer === serviceKey
  const isCron = cronSecret && req.headers.get('x-cron-secret') === cronSecret
  if (!isService && !isCron) return json({ error: 'Unauthorized' }, 401, corsHeaders)

  const admin = createClient(supabaseUrl, serviceKey)
  const body = await req.json().catch(() => ({}))
  const action = String(body.action || 'process')

  const syncCampaignDelivery = async (event: any, status: 'sent' | 'failed'): Promise<void> => {
    const campaignId = typeof event.payload?.campaign_id === 'string' ? event.payload.campaign_id : ''
    const sendId = typeof event.payload?.email_send_id === 'string' ? event.payload.email_send_id : ''
    if (!/^[0-9a-f-]{36}$/i.test(campaignId) || !/^[0-9a-f-]{36}$/i.test(sendId)) return

    const sendUpdate = status === 'sent'
      ? { status: 'sent', sent_at: new Date().toISOString() }
      : { status: 'failed' }
    await admin.from('email_sends').update(sendUpdate).eq('id', sendId).eq('campaign_id', campaignId)
    await admin.rpc('reconcile_email_campaign', { p_campaign_id: campaignId })
  }

  const sendOne = async (eventId: string): Promise<{ id: string; status: string; error?: string }> => {
    const { data: eventRows } = await admin.from('email_events').select('*').eq('id', eventId).limit(1)
    const event = eventRows?.[0]
    if (!event) return { id: eventId, status: 'missing' }
    if (event.status !== 'queued') {
      if (event.status === 'sent' || event.status === 'failed') await syncCampaignDelivery(event, event.status)
      return { id: eventId, status: event.status }
    }

    // Atomic claim: the insert trigger and campaign sender can invoke this
    // endpoint concurrently for the same event. Only one invocation may send.
    const { data: claimed, error: claimError } = await admin.from('email_events')
      .update({ status: 'processing', error: null })
      .eq('id', eventId)
      .eq('status', 'queued')
      .select('id')
      .maybeSingle()
    if (claimError) return { id: eventId, status: 'failed', error: 'Unable to claim email event' }
    if (!claimed) {
      const { data: currentRows } = await admin.from('email_events').select('status').eq('id', eventId).limit(1)
      return { id: eventId, status: currentRows?.[0]?.status || 'missing' }
    }

    const { data: templateRows } = await admin
      .from('transactional_email_templates')
      .select('key, subject, body_html, body_text')
      .eq('key', event.template)
      .eq('active', true)
      .limit(1)
    const template = templateRows?.[0]
    if (!template) {
      await admin.from('email_events').update({ status: 'failed', error: 'unknown template' }).eq('id', eventId).eq('status', 'processing')
      await syncCampaignDelivery(event, 'failed')
      return { id: eventId, status: 'failed', error: 'unknown template' }
    }

    let from = defaultFrom
    if (event.business_id) {
      const { data: domains } = await admin
        .from('business_email_domains')
        .select('domain, from_addresses')
        .eq('business_id', event.business_id)
        .eq('status', 'verified')
        .limit(1)
      const domain = domains?.[0]
      if (domain?.domain) {
        const local = domain.from_addresses?.[0] || 'notifications'
        from = `${local}@${domain.domain}`
      }
    }

    if (transport !== 'resend' && transport !== 'stalwart') {
      const message = 'Unsupported EMAIL_TRANSPORT configuration'
      await admin.from('email_events').update({ status: 'failed', error: message }).eq('id', eventId).eq('status', 'processing')
      await syncCampaignDelivery(event, 'failed')
      return { id: eventId, status: 'failed', error: message }
    }
    if (transport === 'stalwart' && (!mailGatewayUrl || !mailGatewayToken || Boolean(cfAccessClientId) !== Boolean(cfAccessClientSecret))) {
      const message = 'Avenize mail gateway is not configured'
      await admin.from('email_events').update({ status: 'failed', error: message }).eq('id', eventId).eq('status', 'processing')
      await syncCampaignDelivery(event, 'failed')
      return { id: eventId, status: 'failed', error: message }
    }
    if (transport === 'resend' && !resendKey) {
      const message = 'RESEND_API_KEY not configured'
      await admin.from('email_events').update({ status: 'failed', error: message }).eq('id', eventId).eq('status', 'processing')
      await syncCampaignDelivery(event, 'failed')
      return { id: eventId, status: 'failed', error: message }
    }

    const rendered = renderEmail(template, { ...(event.payload ?? {}), subject: event.subject })
    let res: Response
    try {
      const endpoint = transport === 'stalwart'
        ? `${mailGatewayUrl!.replace(/\/+$/, '')}/v1/send`
        : 'https://api.resend.com/emails'
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Idempotency-Key': event.id,
        Authorization: `Bearer ${transport === 'stalwart' ? mailGatewayToken : resendKey}`,
      }
      if (transport === 'stalwart' && cfAccessClientId && cfAccessClientSecret) {
        headers['CF-Access-Client-Id'] = cfAccessClientId
        headers['CF-Access-Client-Secret'] = cfAccessClientSecret
      }
      res = await fetchWithTimeout(endpoint, {
        method: 'POST',
        headers,
        body: JSON.stringify({
          from,
          to: [event.recipient],
          subject: rendered.subject,
          html: rendered.html,
          text: rendered.text,
        }),
      })
    } catch (error) {
      const message = error instanceof DOMException && error.name === 'AbortError'
        ? 'Mail transport timed out; safe retry pending'
        : 'Mail transport outcome uncertain; safe retry pending'
      // Keep the claim processing. The gateway uses the event UUID as a
      // durable idempotency key and quarantines ambiguous SMTP outcomes.
      await admin.from('email_events').update({ error: message }).eq('id', eventId).eq('status', 'processing')
      return { id: eventId, status: 'processing', error: message }
    }

    const resBody = await res.json().catch(() => null)
    const providerMessageId = transport === 'stalwart' ? resBody?.message_id : resBody?.id
    const accepted = transport === 'stalwart' ? resBody?.status === 'accepted' : Boolean(resBody?.id)

    if (transport === 'stalwart' && (resBody?.status === 'uncertain' || resBody?.status === 'processing')) {
      const message = 'SMTP outcome requires gateway reconciliation; automatic duplicate submission is blocked'
      await admin.from('email_events').update({ error: message }).eq('id', eventId).eq('status', 'processing')
      return { id: eventId, status: 'processing', error: message }
    }

    if (!res.ok || !accepted || !providerMessageId) {
      const message = resBody?.message || resBody?.error || `HTTP ${res.status}`
      const retryable = res.status === 429 || res.status >= 500 || res.ok || resBody?.name === 'concurrent_idempotent_requests'
      if (retryable) {
        await admin.from('email_events').update({ error: `${message}; safe retry pending` }).eq('id', eventId).eq('status', 'processing')
        return { id: eventId, status: 'processing', error: message }
      }
      await admin.from('email_events').update({ status: 'failed', error: message }).eq('id', eventId).eq('status', 'processing')
      await syncCampaignDelivery(event, 'failed')
      return { id: eventId, status: 'failed', error: message }
    }

    await admin
      .from('email_events')
      .update({ status: 'sent', provider_message_id: providerMessageId, provider: transport })
      .eq('id', eventId)
      .eq('status', 'processing')
    await syncCampaignDelivery(event, 'sent')
    return { id: eventId, status: 'sent' }
  }

  const lookupGatewaySubmission = async (eventId: string): Promise<
    { state: 'accepted'; messageId: string } |
    { state: 'not_found' | 'pending' | 'unavailable' }
  > => {
    if (!mailGatewayUrl || !mailGatewayToken) return { state: 'unavailable' }
    const headers: Record<string, string> = { Authorization: `Bearer ${mailGatewayToken}` }
    if (cfAccessClientId && cfAccessClientSecret) {
      headers['CF-Access-Client-Id'] = cfAccessClientId
      headers['CF-Access-Client-Secret'] = cfAccessClientSecret
    }
    try {
      const response = await fetchWithTimeout(
        `${mailGatewayUrl.replace(/\\/+$/, '')}/v1/status/${encodeURIComponent(eventId)}`,
        { method: 'GET', headers },
      )
      const result = await response.json().catch(() => null)
      if (response.ok && result?.status === 'accepted' && typeof result.message_id === 'string') {
        return { state: 'accepted', messageId: result.message_id }
      }
      if (response.status === 404 && result?.error === 'submission_not_found') {
        return { state: 'not_found' }
      }
      if (response.ok && (result?.status === 'processing' || result?.status === 'uncertain')) {
        return { state: 'pending' }
      }
      return { state: 'unavailable' }
    } catch {
      return { state: 'unavailable' }
    }
  }

  if (action === 'send') {
    const emailEventId = String(body.emailEventId || '')
    if (!emailEventId) return json({ error: 'emailEventId is required' }, 400, corsHeaders)
    return json(await sendOne(emailEventId), 200, corsHeaders)
  }

  if (action === 'process') {
    const limit = Math.min(Number(body.limit) || 25, 100)
    const now = Date.now()
    const staleBefore = new Date(now - 5 * 60 * 1000).toISOString()
    // Resend retains idempotency keys for 24h; Stalwart gateway keys are
    // persisted in its durable SQLite ledger. Keep transport-specific windows.
    const retryWindowMs = transport === 'resend' ? 23 * 60 * 60 * 1000 : 30 * 24 * 60 * 60 * 1000
    const retryCutoff = new Date(now - retryWindowMs).toISOString()

    const { data: expiredProcessing } = await admin.from('email_events')
      .select('*').eq('status', 'processing').lt('updated_at', retryCutoff).limit(limit)
    for (const event of expiredProcessing ?? []) {
      if (transport === 'stalwart') {
        const gatewayState = await lookupGatewaySubmission(event.id)
        if (gatewayState.state === 'accepted') {
          await admin.from('email_events').update({
            status: 'sent',
            provider: 'stalwart',
            provider_message_id: gatewayState.messageId,
            error: null,
          }).eq('id', event.id).eq('status', 'processing')
          await syncCampaignDelivery(event, 'sent')
          continue
        }
        if (gatewayState.state !== 'not_found') continue
      }
      const { data: failedRows } = await admin.from('email_events')
        .update({ status: 'failed', error: 'Delivery outcome unknown; idempotent retry window expired' })
        .eq('id', event.id).eq('status', 'processing').select('id')
      if (failedRows?.length) await syncCampaignDelivery(event, 'failed')
    }

    const { data: recoverable } = await admin.from('email_events')
      .select('*').eq('status', 'processing')
      .lt('updated_at', staleBefore).gte('updated_at', retryCutoff)
      .order('updated_at', { ascending: true }).limit(limit)
    for (const event of recoverable ?? []) {
      if (transport === 'stalwart') {
        const gatewayState = await lookupGatewaySubmission(event.id)
        if (gatewayState.state === 'accepted') {
          await admin.from('email_events').update({
            status: 'sent',
            provider: 'stalwart',
            provider_message_id: gatewayState.messageId,
            error: null,
          }).eq('id', event.id).eq('status', 'processing')
          await syncCampaignDelivery(event, 'sent')
          continue
        }
        // Only retry when the gateway confirms no idempotency record exists.
        // Uncertain, processing and unreachable states remain quarantined.
        if (gatewayState.state !== 'not_found') continue
      }
      await admin.from('email_events').update({ status: 'queued', error: null })
        .eq('id', event.id).eq('status', 'processing')
    }

    const { data: queued } = await admin
      .from('email_events')
      .select('id')
      .eq('status', 'queued')
      .order('created_at', { ascending: true })
      .limit(limit)
    const results = []
    for (const row of queued ?? []) results.push(await sendOne(row.id))
    return json({ processed: results.length, results }, 200, corsHeaders)
  }

  return json({ error: 'Unknown action' }, 400, corsHeaders)
})