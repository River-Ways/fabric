/**
 * DISPATCH-WEBHOOKS EDGE FUNCTION
 *
 * Server-to-server webhook dispatcher. This endpoint is not a browser API:
 * callers must present a business-scoped webhook secret and requests are never
 * granted browser CORS access.
 */

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

interface DispatchRequest {
  event: string
  payload: Record<string, unknown>
  business_id?: string
  secret?: string
}

const MAX_EVENT_LENGTH = 128
const MAX_PAYLOAD_BYTES = 256 * 1024
const MAX_WEBHOOKS_PER_DISPATCH = 25
const REQUEST_TIMEOUT_MS = 15_000

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: {
    'Content-Type': 'application/json',
    'Cache-Control': 'no-store',
  },
})

function isBlockedHostname(hostname: string): boolean {
  const host = hostname.toLowerCase().replace(/\.$/, '')
  if (!host) return true
  if (host === 'localhost' || host === 'localhost.localdomain') return true
  if (host === 'metadata.google.internal' || host === 'metadata.google.internal.') return true
  if (host === 'instance-data.ec2.internal') return true
  if (host.endsWith('.local') || host.endsWith('.internal') || host.endsWith('.localhost')) return true
  if (host === '0' || host === '0.0.0.0' || host === '127.0.0.1' || host === '::1') return true
  return false
}

function isPrivateIpv4(ip: string): boolean {
  const parts = ip.split('.').map(Number)
  if (parts.length !== 4 || parts.some(n => !Number.isInteger(n) || n < 0 || n > 255)) return false
  const [a, b] = parts
  return a === 0 || a === 10 || a === 127 || (a === 169 && b === 254) ||
    (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168) ||
    (a === 100 && b >= 64 && b <= 127)
}

function isPrivateIpv6(ip: string): boolean {
  const value = ip.toLowerCase().replace(/^\[/, '').replace(/\]$/, '')
  return value === '::1' || value === '::' || value.startsWith('fc') || value.startsWith('fd') || value.startsWith('fe8') || value.startsWith('fe9') || value.startsWith('fea') || value.startsWith('feb')
}

async function assertSafeWebhookUrl(urlStr: string): Promise<URL> {
  let url: URL
  try {
    url = new URL(urlStr)
  } catch {
    throw new Error('Webhook URL is invalid.')
  }

  if (url.protocol !== 'https:') throw new Error('Webhook URL must use HTTPS.')
  if (url.username || url.password) throw new Error('Webhook URL credentials are not allowed.')
  if (url.port && url.port !== '443') throw new Error('Webhook URL must use the default HTTPS port.')
  if (isBlockedHostname(url.hostname)) throw new Error('Webhook destination is not allowed.')

  const hostname = url.hostname
  // Literal IP destinations are checked directly; private/reserved ranges are blocked.
  const ipv4 = hostname.match(/^\d+(?:\.\d+){3}$/)?.[0]
  if (ipv4 && isPrivateIpv4(ipv4)) throw new Error('Webhook destination is not allowed.')
  if (hostname.includes(':') && isPrivateIpv6(hostname)) throw new Error('Webhook destination is not allowed.')

  // Resolve hostnames before connecting. Reject any private/link-local address.
  // This blocks common DNS-based SSRF targets such as RFC1918 and cloud metadata ranges.
  try {
    const addresses = [
      ...(await Deno.resolveDns(hostname, 'A').catch(() => [] as string[])),
      ...(await Deno.resolveDns(hostname, 'AAAA').catch(() => [] as string[])),
    ]
    if (!addresses.length) throw new Error('Webhook destination could not be resolved.')
    if (addresses.some(ip => isPrivateIpv4(ip) || isPrivateIpv6(ip))) {
      throw new Error('Webhook destination is not allowed.')
    }
  } catch (error) {
    if (error instanceof Error && error.message === 'Webhook destination is not allowed.') throw error
    throw new Error('Webhook destination could not be safely resolved.')
  }

  return url
}

function buildOutboundHeaders(
  webhook: { auth_type: string; auth_header: string | null; auth_value: string | null },
  event: string,
  timestamp: string,
): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'X-Avenize-Event': event,
    'X-Avenize-Timestamp': timestamp,
    'User-Agent': 'Avenize-Webhook/1.0',
  }
  if (webhook.auth_type && webhook.auth_type !== 'none' && webhook.auth_value) {
    const headerName = webhook.auth_header || 'Authorization'
    if (!/^[A-Za-z0-9-]{1,64}$/.test(headerName)) throw new Error('Invalid webhook authentication header.')
    if (webhook.auth_type === 'bearer') headers[headerName] = `Bearer ${webhook.auth_value}`
    else if (webhook.auth_type === 'basic') headers[headerName] = `Basic ${webhook.auth_value}`
    else headers[headerName] = webhook.auth_value
  }
  return headers
}

function timingSafeEqual(a: string, b: string): boolean {
  const encoder = new TextEncoder()
  const left = encoder.encode(a)
  const right = encoder.encode(b)
  if (left.length !== right.length) return false
  let diff = 0
  for (let i = 0; i < left.length; i++) diff |= left[i] ^ right[i]
  return diff === 0
}

serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405)

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!supabaseUrl || !supabaseServiceKey) return json({ error: 'Service unavailable' }, 503)

    const rawBody = await req.text()
    if (new TextEncoder().encode(rawBody).byteLength > MAX_PAYLOAD_BYTES) return json({ error: 'Payload too large' }, 413)
    let body: DispatchRequest
    try {
      body = JSON.parse(rawBody) as DispatchRequest
    } catch {
      return json({ error: 'Invalid JSON' }, 400)
    }

    const event = typeof body.event === 'string' ? body.event.trim() : ''
    const businessId = typeof body.business_id === 'string' ? body.business_id.trim() : ''
    const secret = typeof body.secret === 'string' ? body.secret : ''
    if (!event || event.length > MAX_EVENT_LENGTH || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(event)) return json({ error: 'Invalid event' }, 400)
    if (!businessId || !secret) return json({ error: 'Unauthorized' }, 401)
    if (secret.length < 16 || secret.length > 512) return json({ error: 'Unauthorized' }, 401)

    const supabase = createClient(supabaseUrl, supabaseServiceKey)
    const { data: verifyWebhook, error: verifyError } = await supabase
      .from('webhooks')
      .select('id, secret')
      .eq('business_id', businessId)
      .eq('is_active', true)
      .limit(1)
      .maybeSingle()

    if (verifyError || !verifyWebhook || typeof verifyWebhook.secret !== 'string' || !timingSafeEqual(verifyWebhook.secret, secret)) {
      return json({ error: 'Unauthorized' }, 401)
    }

    const { data: webhooks, error: webhookError } = await supabase
      .from('webhooks')
      .select('id,url,auth_type,auth_header,auth_value,last_success_at')
      .eq('business_id', businessId)
      .eq('is_active', true)
      .contains('events', [event])
      .limit(MAX_WEBHOOKS_PER_DISPATCH)

    if (webhookError) {
      console.error('[dispatch-webhooks] lookup failed', webhookError)
      return json({ error: 'Unable to dispatch webhooks' }, 500)
    }
    if (!webhooks?.length) return json({ message: 'No webhooks registered for this event', dispatched: 0 })

    const timestamp = new Date().toISOString()
    const webhookPayload = { event, payload: body.payload && typeof body.payload === 'object' ? body.payload : {}, timestamp }

    const results = await Promise.allSettled(webhooks.map(async (webhook) => {
      const startTime = Date.now()
      try {
        const safeUrl = await assertSafeWebhookUrl(String(webhook.url || ''))
        const response = await fetch(safeUrl, {
          method: 'POST',
          headers: buildOutboundHeaders(webhook, event, timestamp),
          body: JSON.stringify(webhookPayload),
          redirect: 'error',
          signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
        })
        const success = response.ok
        const responseBody = success ? null : (await response.text().catch(() => 'Unable to read response')).slice(0, 4000)
        await supabase.from('webhook_logs').insert({ webhook_id: webhook.id, event, status: success ? 'success' : 'failed', response_status: response.status, response_body: responseBody, duration_ms: Date.now() - startTime })
        await supabase.from('webhooks').update({ last_triggered_at: new Date().toISOString(), last_success_at: success ? new Date().toISOString() : webhook.last_success_at, last_error: success ? null : `HTTP ${response.status}` }).eq('id', webhook.id)
        return { webhook_id: webhook.id, success, status: response.status }
      } catch (error) {
        const message = error instanceof Error ? error.message : 'Webhook delivery failed'
        await supabase.from('webhook_logs').insert({ webhook_id: webhook.id, event, status: 'failed', response_status: null, response_body: message.slice(0, 4000), duration_ms: Date.now() - startTime })
        await supabase.from('webhooks').update({ last_triggered_at: new Date().toISOString(), last_error: message.slice(0, 500) }).eq('id', webhook.id)
        return { webhook_id: webhook.id, success: false, error: 'Webhook delivery failed' }
      }
    }))

    const successful = results.filter(r => r.status === 'fulfilled' && (r.value as { success?: boolean }).success === true).length
    return json({ message: `Dispatched to ${results.length} webhooks`, successful, failed: results.length - successful })
  } catch (error) {
    console.error('[dispatch-webhooks] unexpected failure', error)
    return json({ error: 'Unable to dispatch webhooks' }, 500)
  }
})
