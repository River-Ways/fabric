/**
 * DISPATCH-WEBHOOKS EDGE FUNCTION
 *
 * Dispatches webhook events to registered endpoints.
 * Called by external systems (with business_id + secret) or cron jobs.
 *
 * Usage:
 * POST /functions/v1/dispatch-webhooks
 * Body: { "event": "deal.won", "payload": { ... }, "business_id": "...", "secret": "..." }
 *
 * Security: requires business_id + secret matching an active webhook for that
 * business. Prevents cross-tenant triggering and unauthorized dispatch.
 */

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const MAX_BODY_BYTES = 256 * 1024
const MAX_PAYLOAD_KEYS = 100
const MAX_EVENT_LENGTH = 200
const MAX_RESPONSE_BYTES = 8 * 1024
const WEBHOOK_TIMEOUT_MS = 30000
const WEBHOOK_REQUESTS_PER_MINUTE = 60

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface DispatchRequest {
  event: string
  payload: Record<string, unknown>
  business_id?: string
  secret?: string
}

function isPrivateIp(host: string): boolean {
  const value = host.toLowerCase().replace(/^\[|\]$/g, '')
  if (value === 'localhost' || value === '127.0.0.1' || value === '0.0.0.0' || value === '::1') return true
  if (/^127\./.test(value) || /^10\./.test(value) || /^192\.168\./.test(value)) return true
  if (/^172\.(1[6-9]|2[0-9]|3[01])\./.test(value) || value.startsWith('169.254.')) return true
  if (/^(fc|fd)[0-9a-f]{2}:/i.test(value) || /^fe8[0-9a-f]:/i.test(value)) return true
  if (/^::ffff:(10\.|127\.|169\.254\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)/i.test(value)) return true
  return false
}

function isInternalUrl(urlStr: string): boolean {
  try {
    const url = new URL(urlStr)
    const host = url.hostname
    if (url.protocol !== 'https:') return true
    if (isPrivateIp(host)) return true
    if (host.endsWith('.local') || host.endsWith('.internal')) return true
    return false
  } catch {
    return true
  }
}

async function resolvedPublicHost(hostname: string): Promise<boolean> {
  if (isPrivateIp(hostname) || hostname.endsWith('.local') || hostname.endsWith('.internal')) return false
  if (/^\d{1,3}(?:\.\d{1,3}){3}$/.test(hostname)) return !isPrivateIp(hostname)
  try {
    const [a, aaaa] = await Promise.all([
      Deno.resolveDns(hostname, 'A').catch(() => [] as string[]),
      Deno.resolveDns(hostname, 'AAAA').catch(() => [] as string[]),
    ])
    const addresses = [...a, ...aaaa]
    if (addresses.length === 0) return false
    return addresses.every((address) => !isPrivateIp(address))
  } catch {
    return false
  }
}

function buildOutboundHeaders(webhook: { auth_type: string; auth_header: string | null; auth_value: string | null }, event: string, timestamp: string): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'X-Avenize-Event': event,
    'X-Avenize-Timestamp': timestamp,
    'User-Agent': 'Avenize-Webhook/1.0',
  }
  // Apply configured auth to the outgoing request
  if (webhook.auth_type && webhook.auth_type !== 'none' && webhook.auth_value) {
    const headerName = webhook.auth_header || 'Authorization'
    if (webhook.auth_type === 'bearer') {
      headers[headerName] = `Bearer ${webhook.auth_value}`
    } else if (webhook.auth_type === 'basic') {
      headers[headerName] = `Basic ${webhook.auth_value}`
    } else {
      headers[headerName] = webhook.auth_value // signature, apikey, etc.
    }
  }
  return headers
}

serve(async (req) => {
  // Handle CORS preflight
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    const contentLength = Number(req.headers.get('content-length') || 0)
    if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
      return new Response(JSON.stringify({ error: 'Request body is too large' }), { status: 413, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    const rawBody = await req.text()
    if (new TextEncoder().encode(rawBody).byteLength > MAX_BODY_BYTES) {
      return new Response(JSON.stringify({ error: 'Request body is too large' }), { status: 413, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    let parsed: DispatchRequest
    try { parsed = JSON.parse(rawBody) as DispatchRequest } catch {
      return new Response(JSON.stringify({ error: 'Invalid JSON body' }), { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }
    const { event, payload, business_id, secret } = parsed

    if (!event || event.length > MAX_EVENT_LENGTH) {
      return new Response(
        JSON.stringify({ error: 'Missing event parameter' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (!payload || typeof payload !== 'object' || Array.isArray(payload) || Object.keys(payload).length > MAX_PAYLOAD_KEYS) {
      return new Response(JSON.stringify({ error: 'payload is invalid or too large' }), { status: 413, headers: { ...corsHeaders, 'Content-Type': 'application/json' } })
    }

    if (!business_id || !secret) {
      return new Response(
        JSON.stringify({ error: 'business_id and secret are required' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // SECURITY: Verify the caller knows a valid webhook secret for this business.
    // This prevents unauthorized triggering and cross-tenant access.
    const { data: verifyWebhook, error: verifyError } = await supabase
      .from('webhooks')
      .select('id, secret')
      .eq('business_id', business_id)
      .eq('is_active', true)
      .limit(1)
      .single()

    if (verifyError || !verifyWebhook) {
      return new Response(
        JSON.stringify({ error: 'No active webhook found for this business' }),
        { status: 404, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (verifyWebhook.secret !== secret) {
      return new Response(
        JSON.stringify({ error: 'Invalid secret' }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    const { data: allowed, error: rateError } = await supabase.rpc('check_edge_rate_limit', { p_identifier: business_id, p_action: 'webhook_dispatch', p_max_attempts: WEBHOOK_REQUESTS_PER_MINUTE, p_window_seconds: 60 })
    if (rateError) throw new Error('Webhook rate limit unavailable')
    if (allowed !== true) return new Response(JSON.stringify({ error: 'Webhook dispatch rate limit exceeded' }), { status: 429, headers: { ...corsHeaders, 'Content-Type': 'application/json', 'Retry-After': '60' } })

    const timestamp = new Date().toISOString()
    const webhookPayload = { event, payload, timestamp }

    // Find active webhooks subscribed to this event, scoped to this business
    const { data: webhooks, error: webhookError } = await supabase
      .from('webhooks')
      .select('*')
      .eq('business_id', business_id)
      .eq('is_active', true)
      .contains('events', [event])

    if (webhookError) {
      console.error('Error fetching webhooks:', webhookError)
      return new Response(
        JSON.stringify({ error: 'Failed to fetch webhooks' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    if (!webhooks || webhooks.length === 0) {
      return new Response(
        JSON.stringify({ message: 'No webhooks registered for this event', dispatched: 0 }),
        { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      )
    }

    // Dispatch to all matching webhooks
    const results = await Promise.allSettled(
      webhooks.map(async (webhook: { id: string; url: string; auth_type: string; auth_header: string | null; auth_value: string | null; last_success_at: string | null }) => {
        const startTime = Date.now()

        // SSRF check
        if (isInternalUrl(webhook.url) || !(await resolvedPublicHost(new URL(webhook.url).hostname))) {
          await supabase.from('webhook_logs').insert({
            webhook_id: webhook.id,
            event,
            status: 'failed',
            response_status: null,
            response_body: 'Blocked: internal URL not allowed',
            duration_ms: 0,
          })
          return { webhook_id: webhook.id, success: false, error: 'Blocked: internal URL not allowed' }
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

          await supabase.from('webhook_logs').insert({
            webhook_id: webhook.id,
            event,
            status: success ? 'success' : 'failed',
            response_status: response.status,
            response_body: success ? null : await (async () => {
              const length = Number(response.headers.get('content-length') || 0)
              if (Number.isFinite(length) && length > MAX_RESPONSE_BYTES) return '[response body truncated: size limit exceeded]'
              if (!response.body) return ''
              const reader = response.body.getReader()
              const decoder = new TextDecoder()
              let total = 0
              let body = ''
              try {
                while (true) {
                  const { done, value } = await reader.read()
                  if (done) break
                  total += value.byteLength
                  if (total > MAX_RESPONSE_BYTES) { await reader.cancel(); return '[response body truncated: size limit exceeded]' }
                  body += decoder.decode(value, { stream: true })
                }
                return body + decoder.decode()
              } finally { reader.releaseLock() }
            })(),
            duration_ms: duration,
          })

          await supabase.from('webhooks').update({
            last_triggered_at: new Date().toISOString(),
            last_success_at: success ? new Date().toISOString() : webhook.last_success_at,
            last_error: success ? null : `HTTP ${response.status}: ${response.statusText}`,
          }).eq('id', webhook.id)

          return { webhook_id: webhook.id, success, status: response.status }
        } catch (error) {
          const duration = Date.now() - startTime
          const errorMessage = error instanceof Error ? error.message : 'Unknown error'

          await supabase.from('webhook_logs').insert({
            webhook_id: webhook.id,
            event,
            status: 'failed',
            response_status: null,
            response_body: errorMessage,
            duration_ms: duration,
          })

          await supabase.from('webhooks').update({
            last_triggered_at: new Date().toISOString(),
            last_error: errorMessage,
          }).eq('id', webhook.id)

          return { webhook_id: webhook.id, success: false, error: errorMessage }
        }
      })
    )

    const successful = results.filter(r => r.status === 'fulfilled' && (r as PromiseFulfilledResult<unknown>).value && (r as PromiseFulfilledResult<{success: boolean}>).value.success).length
    const failed = results.length - successful

    return new Response(
      JSON.stringify({
        message: `Dispatched to ${results.length} webhooks`,
        successful,
        failed,
        results,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )

  } catch (error) {
    console.error('Webhook dispatch error:', error)
    return new Response(
      JSON.stringify({ error: error instanceof Error ? error.message : 'Unknown error' }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    )
  }
})
