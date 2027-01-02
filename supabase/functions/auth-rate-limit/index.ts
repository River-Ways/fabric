import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
  'https://avenize.riverwayse.com',
  'capacitor://localhost',
  'http://localhost:5173',
  'http://127.0.0.1:5173',
])

const LIMITS = {
  email: { maxAttempts: 5, windowSeconds: 300, lockoutSeconds: 900 },
  ip: { maxAttempts: 30, windowSeconds: 300, lockoutSeconds: 900 },
} as const

type Action = 'login' | 'signup' | 'password_reset'
type Operation = 'check' | 'attempt' | 'failure' | 'success'

function response(body: unknown, status: number, origin: string | null): Response {
  const headers = new Headers({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' })
  if (origin && ALLOWED_ORIGINS.has(origin)) {
    headers.set('Access-Control-Allow-Origin', origin)
    headers.set('Vary', 'Origin')
  }
  return new Response(JSON.stringify(body), { status, headers })
}

async function digestIdentifier(kind: 'email' | 'ip', value: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  )
  const signature = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(`avenize-auth-rate-limit:v1:${kind}:${value}`))
  return `${kind}:${Array.from(new Uint8Array(signature), (b) => b.toString(16).padStart(2, '0')).join('')}`
}

function normalizeResult(data: unknown): { allowed: boolean; attempts: number; retryAfterSeconds: number } | null {
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') return null
  const value = row as Record<string, unknown>
  if (typeof value.allowed !== 'boolean') return null
  return {
    allowed: value.allowed,
    attempts: typeof value.attempts === 'number' ? value.attempts : 0,
    retryAfterSeconds: typeof value.retry_after === 'number' ? value.retry_after : 0,
  }
}

Deno.serve(async (req) => {
  const origin = req.headers.get('origin')
  if (req.method === 'OPTIONS') {
    if (origin && !ALLOWED_ORIGINS.has(origin)) return response({ error: 'Origin not allowed' }, 403, null)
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
  if (req.method !== 'POST') return response({ error: 'POST only' }, 405, origin)
  if (origin && !ALLOWED_ORIGINS.has(origin)) return response({ error: 'Origin not allowed' }, 403, null)
  if (Number(req.headers.get('content-length') || 0) > 4096) return response({ error: 'Request too large' }, 413, origin)

  let body: Record<string, unknown>
  try {
    const parsed: unknown = await req.json()
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return response({ error: 'Invalid request' }, 400, origin)
    body = parsed as Record<string, unknown>
  } catch {
    return response({ error: 'Invalid JSON' }, 400, origin)
  }

  if (Object.keys(body).some((key) => !['email', 'action', 'operation'].includes(key))) {
    return response({ error: 'Unknown request fields' }, 400, origin)
  }
  const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : ''
  const action = body.action as Action
  const operation = body.operation as Operation
  if (!email || email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return response({ error: 'A valid email is required' }, 400, origin)
  }
  if (!['login', 'signup', 'password_reset'].includes(action) || !['check', 'attempt', 'failure', 'success'].includes(operation)) {
    return response({ error: 'Invalid rate-limit operation' }, 400, origin)
  }

  // Supabase's edge gateway sets cf-connecting-ip. Never trust client-supplied forwarding headers.
  const url = Deno.env.get('SUPABASE_URL')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !serviceKey) return response({ error: 'Rate-limit service unavailable' }, 503, origin)

  const client = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } })
  async function reportRateLimitUnavailable(): Promise<void> {
    const { error } = await client.rpc('log_platform_error', {
      p_source: 'auth',
      p_severity: 'error',
      p_message: 'Authentication rate-limit service unavailable',
      p_source_detail: 'auth.rate-limit',
      p_business_id: null,
      p_stack: null,
      p_client_event_id: crypto.randomUUID(),
    })
    if (error) console.error('auth rate-limit alert ingest failed', error.code || 'unknown')
  }
  const ip = req.headers.get('cf-connecting-ip')?.trim()
  if (!ip || ip.length > 128) {
    await reportRateLimitUnavailable()
    return response({ error: 'Trusted client address unavailable' }, 503, origin)
  }
  const [emailId, ipId] = await Promise.all([
    digestIdentifier('email', email, serviceKey),
    digestIdentifier('ip', ip, serviceKey),
  ])

  const buckets = [
    { identifier: emailId, limits: LIMITS.email },
    { identifier: ipId, limits: LIMITS.ip },
  ]

  async function reportAuthFailure(): Promise<void> {
    const { error } = await client.rpc('log_platform_error', {
      p_source: 'auth',
      p_severity: 'error',
      p_message: `${action} authentication attempt failed`,
      p_source_detail: `auth.${action}`,
      p_business_id: null,
      p_stack: null,
      p_client_event_id: crypto.randomUUID(),
    })
    if (error) console.error('auth failure alert ingest failed', error.code || 'unknown')
  }

  if (operation === 'success') {
    for (const bucket of buckets) {
      const { error } = await client.rpc('reset_auth_rate_limit', {
        p_identifier: bucket.identifier, p_action: action,
      })
      if (error) { await reportRateLimitUnavailable(); return response({ error: 'Rate-limit service unavailable' }, 503, origin) }
    }
    return response({ allowed: true, attempts: 0, retryAfterSeconds: 0 }, 200, origin)
  }

  let verdicts: Array<{ allowed: boolean; attempts: number; retryAfterSeconds: number }> = []
  for (const bucket of buckets) {
    const params = {
      p_identifier: bucket.identifier,
      p_action: action,
      p_max_attempts: bucket.limits.maxAttempts,
      p_window_seconds: bucket.limits.windowSeconds,
      p_lockout_seconds: bucket.limits.lockoutSeconds,
    }
    const { data, error } = operation === 'check'
      ? await client.rpc('check_auth_rate_limit', params)
      : await client.rpc('record_auth_failure', params)
    if (error) { await reportRateLimitUnavailable(); return response({ error: 'Rate-limit service unavailable' }, 503, origin) }
    const verdict = normalizeResult(data)
    if (!verdict) { await reportRateLimitUnavailable(); return response({ error: 'Rate-limit service returned an invalid response' }, 503, origin) }
    verdicts.push(verdict)
  }

  if (operation === 'failure') await reportAuthFailure()

  const blocked = verdicts.find((verdict) => !verdict.allowed)
  const attempts = Math.max(...verdicts.map((verdict) => verdict.attempts))
  const retryAfterSeconds = Math.max(0, ...verdicts.map((verdict) => verdict.retryAfterSeconds))
  return response({ allowed: !blocked, attempts, retryAfterSeconds }, 200, origin)
})
