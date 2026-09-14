/**
 * DISPATCH-WEBHOOKS EDGE FUNCTION
 *
 * Dispatches webhook events to registered endpoints.
 *
 * Security boundaries:
 * - requires a valid active webhook secret scoped to the requested business
 * - applies an atomic database-backed business rate limit
 * - validates event/payload shape and bounds request size
 * - permits only HTTPS webhook destinations
 * - blocks private, loopback, link-local and internal hostnames/IPs
 * - resolves DNS before egress and rejects private resolved addresses
 * - applies a hard outbound timeout and bounds captured response data
 */

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}
const MAX_BODY_BYTES = 256 * 1024
const MAX_EVENT_LENGTH = 128
const MAX_PAYLOAD_KEYS = 100
const MAX_RESPONSE_BYTES = 8 * 1024
const WEBHOOK_TIMEOUT_MS = 30_000
const WEBHOOK_REQUESTS_PER_MINUTE = 60

interface DispatchRequest {
  event: string
  payload: Record<string, unknown>
  business_id?: string
  secret?: string
}

function isPrivateIp(host: string): boolean {
  const normalized = host.replace(/^\[/, '').replace(/\]$/, '').toLowerCase()
  if (normalized === 'localhost' || normalized === '127.0.0.1' || normalized === '0.0.0.0' || normalized === '::1') return true
  if (normalized.startsWith('10.') || normalized.startsWith('192.168.') || normalized.startsWith('169.254.')) return true
  if (normalized.match(/^172\.(1[6-9]|2[0-9]|3[01])\./)) return true
  if (normalized === '::' || normalized.startsWith('fc') || normalized.startsWith('fd') || normalized.startsWith('fe80:')) return true
  return false
}

function isInternalUrl(urlStr: string): boolean {
  try {
    const url = new URL(urlStr)
    if (url.protocol !== 'https:') return true
    const host = url.hostname.toLowerCase()
    if (isPrivateIp(host)) return true
    if (host.endsWith('.local') || host.endsWith('.internal')) return true
    return false
  } catch {
    return true
  }
}

async function resolvesToPublicAddress(hostname: string): Promise<boolean> {
  if (isPrivateIp(hostname)) return false
  try {
    const addresses = [
      ...(await Deno.resolveDns(hostname, 'A').catch(() => [] as string[])),
      ...(await Deno.resolveDns(hostname, 'AAAA').catch(() => [] as string[])),
    ]
    if (addresses.length === 0) return false
    return addresses.every((address) => !isPrivateIp(address))
  } catch {
    return false
  }
}

async function readResponseSnippet(response: Response): Promise<string | null> {
  if (response.ok) return null
  const declaredLength = Number(response.headers.get('content-length') || 0)
  if (declaredLength > MAX_RESPONSE_BYTES) return 'Response body exceeded capture limit'
  if (!response.body) return null

  const reader = response.body.getReader()
  const chunks: Uint8Array[] = []
  let total = 0
  try {
    while (total < MAX_RESPONSE_BYTES) {
      const { done, value } = await reader.read()
      if (done) break
      if (!value) continue
      const remaining = MAX_RESPONSE_BYTES - total
      const chunk = value.byteLength > remaining ? value.slice(0, remaining) : value
      chunks.push(chunk)
      total += chunk.byteLength
      if (value.byteLength > remaining) break
    }
  } finally {
    await reader.cancel().catch(() => undefined)
  }
  const bytes = new Uint8Array(total)
  let offset = 0
  for (const chunk of chunks) {
    bytes.set(chunk, offset)
    offset += chunk.byteLength
  }
  return new TextDecoder().decode(bytes)
}

function buildOutboundHeaders(webhook: { auth_type: string; auth_header: string | null; auth_value: string | null }, event: string, timestamp: string): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'X-Avenize-Event': event,
    'X-Avenize-Timestamp': timestamp,
    'User-Agent': 'Avenize-Webhook/1.0',
  }
  if (webhook.auth_type && webhook.auth_type !== 'none' && webhook.auth_value) {
    const headerName = webhook.auth_header || 'Authorization'
    if (webhook.auth_type === 'bearer') headers[headerName] = `Bearer ${webhook.auth_value}`
    else if (webhook.auth_type === 'basic') headers[headerName] = `Basic ${webhook.auth_value}`
    else headers[headerName] = webhook.auth_value
  }
  return headers
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  try {
    const contentLength = Number(req.headers.get('content-length') || 0)
    if (contentLength > MAX_BODY_BYTES) return json({ error: 'Request body too large' }, 413)

    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    const rawBody = await req.text()
    if (new TextEncoder().encode(rawBody).byteLength > MAX_BODY_BYTES) return json({ error: 'Request body too large' }, 413)
    const parsed = JSON.parse(rawBody) as Partial<DispatchRequest>
    const event = typeof parsed.event === 'string' ? parsed.event.trim() : ''
    const payload = parsed.payload
    const business_id = typeof parsed.business_id === 'string' ? parsed.business_id : ''
    const secret = typeof parsed.secret === 'string' ? parsed.secret : ''

    if (!event || event.length > MAX_EVENT_LENGTH) return json({ error: 'Invalid event parameter' }, 400)
    if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return json({ error: 'payload must be an object' }, 400)
    if (Object.keys(payload).length > MAX_PAYLOAD_KEYS) return json({ error: 'payload has too many fields' }, 400)
    if (!business_id || !secret) return json({ error: 'business_id and secret are required' }, 401)

    const { data: verifyWebhook, error: verifyError } = await supabase
      .from('webhooks')
      .select('id, secret')
      .eq('business_id', business_id)
      .eq('is_active', true)
      .limit(1)
      .single()
    if (verifyError || !verifyWebhook) return json({ error: 'No active webhook found for this business' }, 404)
    if (verifyWebhook.secret !== secret) return json({ error: 'Invalid secret' }, 403)

    const { data: rateLimit, error: rateLimitError } = await supabase.rpc('check_edge_rate_limit', {
      p_identifier: business_id,
      p_action: 'dispatch_webhooks',
      p_max_attempts: WEBHOOK_REQUESTS_PER_MINUTE,
      p_window_seconds: 60,
    })
    const rateRow = Array.isArray(rateLimit) ? rateLimit[0] : rateLimit
    if (rateLimitError || !rateRow || rateRow.allowed !== true) {
      const retryAfter = typeof rateRow?.retry_after === 'number' ? rateRow.retry_after : 60
      return new Response(JSON.stringify({ error: 'Webhook dispatch rate limit exceeded' }), {
        status: 429,
        headers: { ...corsHeaders, 'Content-Type': 'application/json', 'Retry-After': String(Math.max(1, retryAfter)) },
      })
    }

    const timestamp = new Date().toISOString()
    const webhookPayload = { event, payload, timestamp }

    const { data: webhooks, error: webhookError } = await supabase
      .from('webhooks')
      .select('*')
      .eq('business_id', business_id)
      .eq('is_active', true)
      .contains('events', [event])
    if (webhookError) return json({ error: 'Failed to fetch webhooks' }, 500)
    if (!webhooks || webhooks.length === 0) return json({ message: 'No webhooks registered for this event', dispatched: 0 })

    const results = await Promise.allSettled(
      webhooks.map(async (webhook: { id: string; url: string; auth_type: string; auth_header: string | null; auth_value: string | null; last_success_at: string | null }) => {
        const startTime = Date.now()
        if (isInternalUrl(webhook.url) || !(await resolvesToPublicAddress(new URL(webhook.url).hostname))) {
          await supabase.from('webhook_logs').insert({ webhook_id: webhook.id, event, status: 'failed', response_status: null, response_body: 'Blocked: destination must resolve only to public HTTPS addresses', duration_ms: 0 })
          return { webhook_id: webhook.id, success: false, error: 'Blocked: non-public HTTPS URL' }
        }
        try {
          const response = await fetch(webhook.url, {
            method: 'POST',
            headers: buildOutboundHeaders(webhook, event, timestamp),
            body: JSON.stringify(webhookPayload),
            signal: AbortSignal.timeout(WEBHOOK_TIMEOUT_MS),
          })
          const duration = Date.now() - startTime
          const success = response.ok
          const responseBody = await readResponseSnippet(response)
          await supabase.from('webhook_logs').insert({ webhook_id: webhook.id, event, status: success ? 'success' : 'failed', response_status: response.status, response_body: responseBody, duration_ms: duration })
          await supabase.from('webhooks').update({ last_triggered_at: new Date().toISOString(), last_success_at: success ? new Date().toISOString() : webhook.last_success_at, last_error: success ? null : `HTTP ${response.status}: ${response.statusText}` }).eq('id', webhook.id)
          return { webhook_id: webhook.id, success, status: response.status }
        } catch (error) {
          const duration = Date.now() - startTime
          const errorMessage = error instanceof Error ? error.message : 'Unknown error'
          await supabase.from('webhook_logs').insert({ webhook_id: webhook.id, event, status: 'failed', response_status: null, response_body: errorMessage.slice(0, MAX_RESPONSE_BYTES), duration_ms: duration })
          await supabase.from('webhooks').update({ last_triggered_at: new Date().toISOString(), last_error: errorMessage.slice(0, MAX_RESPONSE_BYTES) }).eq('id', webhook.id)
          return { webhook_id: webhook.id, success: false, error: 'Webhook delivery failed' }
        }
      })
    )

    const successful = results.filter(r => r.status === 'fulfilled' && (r as PromiseFulfilledResult<{success: boolean}>).value.success).length
    return json({ message: `Dispatched to ${results.length} webhooks`, successful, failed: results.length - successful, results })
  } catch (error) {
    if (error instanceof SyntaxError) return json({ error: 'Invalid JSON body' }, 400)
    console.error('Webhook dispatch error:', error)
    return json({ error: 'Webhook dispatch failed' }, 500)
  }
})