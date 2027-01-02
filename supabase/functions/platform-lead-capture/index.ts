import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'capacitor://localhost',
  'http://localhost:5173',
  'http://127.0.0.1:5173',
])

function json(body: unknown, status: number, origin: string | null): Response {
  const headers = new Headers({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' })
  if (origin && ALLOWED_ORIGINS.has(origin)) {
    headers.set('Access-Control-Allow-Origin', origin)
    headers.set('Vary', 'Origin')
  }
  return new Response(JSON.stringify(body), { status, headers })
}

function clientIp(req: Request): string | null {
  // Supabase's edge gateway sets this header; never trust client-supplied forwarding headers.
  const ip = req.headers.get('cf-connecting-ip')?.trim()
  return ip && ip.length <= 64 && !ip.includes(',') && !/\s/.test(ip) ? ip : null
}

async function hashIp(ip: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  )
  const digest = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(`avenize-platform-lead-ip:v1:${ip}`))
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('')
}

Deno.serve(async (req) => {
  const origin = req.headers.get('origin')
  if (req.method === 'OPTIONS') {
    if (origin && !ALLOWED_ORIGINS.has(origin)) return json({ error: 'Origin not allowed' }, 403, null)
    return new Response(null, {
      status: 204,
      headers: {
        'Access-Control-Allow-Origin': origin || 'null',
        'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Access-Control-Max-Age': '600',
        'Vary': 'Origin',
      },
    })
  }
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405, origin)
  if (!origin || !ALLOWED_ORIGINS.has(origin)) return json({ error: 'Origin not allowed' }, 403, null)
  if (Number(req.headers.get('content-length') || 0) > 8192) return json({ error: 'Request too large' }, 413, origin)

  let body: Record<string, unknown>
  try {
    const parsed: unknown = await req.json()
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return json({ error: 'Invalid request' }, 400, origin)
    body = parsed as Record<string, unknown>
  } catch {
    return json({ error: 'Invalid JSON' }, 400, origin)
  }

  if (Object.keys(body).some((key) => !['request_id', 'name', 'email', 'message', 'source'].includes(key))) {
    return json({ error: 'Unknown request fields' }, 400, origin)
  }
  const requestId = typeof body.request_id === 'string' ? body.request_id : ''
  const name = typeof body.name === 'string' ? body.name.trim() : ''
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : ''
  const message = typeof body.message === 'string' ? body.message.trim() : ''
  const source = typeof body.source === 'string' ? body.source.trim().slice(0, 500) : 'direct'
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestId)
    || name.length < 1 || name.length > 120
    || email.length < 3 || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
    || message.length < 1 || message.length > 2000) {
    return json({ error: 'Please check the form and try again' }, 400, origin)
  }

  const ip = clientIp(req)
  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return json({ error: 'Lead service is temporarily unavailable' }, 503, origin)

  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } })

  async function reportLeadFailure(detail: string): Promise<void> {
    const { error } = await admin.rpc('log_platform_error', {
      p_source: 'edge-function',
      p_severity: 'error',
      p_message: 'Website lead capture failed',
      p_source_detail: detail,
      p_business_id: null,
      p_stack: null,
      p_client_event_id: crypto.randomUUID(),
    })
    if (error) console.error('lead failure alert ingest failed', error.code || 'unknown')
  }

  if (!ip) { await reportLeadFailure('platform-lead-capture.trusted-ip-unavailable'); return json({ error: 'Lead service is temporarily unavailable' }, 503, origin) }
  const identifier = await hashIp(ip, serviceKey)
  const { data: limitRows, error: limitError } = await admin.rpc('consume_platform_lead_rate_limit', {
    p_identifier: identifier,
  })
  if (limitError) { await reportLeadFailure('platform-lead-capture.rate-limit'); return json({ error: 'Lead service is temporarily unavailable' }, 503, origin) }
  const limit = Array.isArray(limitRows) ? limitRows[0] : limitRows
  if (!limit || typeof limit.allowed !== 'boolean') { await reportLeadFailure('platform-lead-capture.invalid-rate-limit-response'); return json({ error: 'Lead service is temporarily unavailable' }, 503, origin) }
  if (!limit.allowed) return json({ error: 'Too many messages. Please try again later.' }, 429, origin)

  const { error } = await admin.rpc('submit_platform_lead', {
    p_request_id: requestId,
    p_name: name,
    p_email: email,
    p_message: message,
    p_source: source || 'direct',
  })
  if (error) {
    await reportLeadFailure('platform-lead-capture.persistence')
    console.error('platform lead insert failed', error.code || 'unknown')
    return json({ error: 'Your message could not be sent. Please try again.' }, 500, origin)
  }
  return json({ success: true }, 200, origin)
})
