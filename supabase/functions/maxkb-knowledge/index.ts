// MaxKB knowledge adapter for Avenize.
// This is an optional, isolated document-Q&A service. It does not replace
// Ask Avenize, query live business records, or perform business mutations.
import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
])
const MAX_QUESTION_LENGTH = 2000
const MAX_ANSWER_LENGTH = 12000
const DAILY_CAP = 100
const MAX_REQUEST_BYTES = 16_000
const MAX_UPSTREAM_BYTES = 1_000_000

async function readLimitedText(response: { headers: Headers; body: ReadableStream<Uint8Array> | null }, maxBytes: number): Promise<string> {
  const declaredLength = Number(response.headers.get('Content-Length') || 0)
  if (declaredLength > maxBytes) throw new Error('Response exceeds size limit')
  if (!response.body) return ''
  const reader = response.body.getReader()
  const chunks: Uint8Array[] = []
  let total = 0
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      total += value.byteLength
      if (total > maxBytes) {
        await reader.cancel()
        throw new Error('Response exceeds size limit')
      }
      chunks.push(value)
    }
  } finally {
    reader.releaseLock()
  }
  const merged = new Uint8Array(total)
  let offset = 0
  for (const chunk of chunks) { merged.set(chunk, offset); offset += chunk.byteLength }
  return new TextDecoder().decode(merged)
}

function corsHeaders(origin: string | null): Record<string, string> {
  const allowed = origin && ALLOWED_ORIGINS.has(origin) ? origin : 'https://app.avenize.com'
  return {
    'Access-Control-Allow-Origin': allowed,
    'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Vary': 'Origin',
  }
}

function reply(body: unknown, status = 200, origin: string | null = null): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(origin), 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })
}

function configuredEndpoint(base: string, applicationId: string): string {
  const url = new URL(base)
  // The destination is deployment configuration, never caller-controlled.
  // Require TLS and disallow URL credentials, query strings, and fragments.
  if (url.protocol !== 'https:' || url.username || url.password || url.search || url.hash) {
    throw new Error('Invalid MaxKB base URL configuration')
  }
  if (!applicationId || !/^[a-zA-Z0-9_-]{6,128}$/.test(applicationId)) {
    throw new Error('Invalid MaxKB application ID configuration')
  }
  return `${url.origin}${url.pathname.replace(/\/+$/, '')}/api/application/${encodeURIComponent(applicationId)}/chat/completions`
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get('Origin')
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders(origin) })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, origin)
  if (origin && !ALLOWED_ORIGINS.has(origin)) return reply({ error: 'Origin not allowed' }, 403, origin)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  const maxkbBaseUrl = Deno.env.get('MAXKB_BASE_URL')
  const maxkbApplicationId = Deno.env.get('MAXKB_APPLICATION_ID')
  const maxkbApiKey = Deno.env.get('MAXKB_API_KEY')

  if (!supabaseUrl || !anonKey || !serviceKey || !maxkbBaseUrl || !maxkbApplicationId || !maxkbApiKey) {
    return reply({ error: 'Knowledge assistant is not configured yet.' }, 503, origin)
  }

  const authorization = req.headers.get('Authorization') || ''
  const jwt = authorization.match(/^Bearer\s+(.+)$/i)?.[1]
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, origin)

  const parsedBody = await parseStrictJsonObject(req, MAX_REQUEST_BYTES)
  if (!parsedBody.ok) return reply({ error: parsedBody.error }, parsedBody.status, origin)
  const body = parsedBody.value
  if (rejectUnknownFields(body, ['question']).length) {
    return reply({ error: 'Unknown request fields' }, 400, origin)
  }
  const rawQuestion = body.question
  if (typeof rawQuestion !== 'string') {
    return reply({ error: 'Ask a question about your company documents.' }, 400, origin)
  }
  const question = rawQuestion.trim()
  if (!question) return reply({ error: 'Ask a question about your company documents.' }, 400, origin)
  if (question.length > MAX_QUESTION_LENGTH) {
    return reply({ error: `Question must be ${MAX_QUESTION_LENGTH} characters or fewer.` }, 413, origin)
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  })
  const service = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  })

  try {
    const { data: authData, error: authError } = await userClient.auth.getUser()
    const user = authData?.user
    if (authError || !user) return reply({ error: 'Unauthorized' }, 401, origin)

    // Match the existing Ask Avenize membership boundary. Use the caller JWT
    // for membership and all tenant-scoped reads; service role is only used for
    // the existing recipient-scoped conversation log and metadata event.
    const { data: staffRows, error: staffError } = await userClient
      .from('staff')
      .select('id,business_id')
      .eq('user_id', user.id)
      .eq('is_active', true)
    if (staffError) return reply({ error: 'Unable to resolve business membership.' }, 500, origin)
    const memberBusinessIds = [...new Set((staffRows || []).map((row: { business_id: string }) => row.business_id).filter(Boolean))]
    if (!memberBusinessIds.length) return reply({ error: 'No active business membership.' }, 403, origin)
    if (memberBusinessIds.length !== 1) return reply({ error: 'Multiple active business memberships found. Select a business first.' }, 409, origin)
    const staff = (staffRows || []).find((row: { business_id: string }) => row.business_id === memberBusinessIds[0])
    if (!staff?.business_id) return reply({ error: 'No active business membership.' }, 403, origin)

    const startOfDay = new Date()
    startOfDay.setHours(0, 0, 0, 0)
    const { count, error: countError } = await service
      .from('copilot_messages')
      .select('id', { count: 'exact', head: true })
      .eq('business_id', staff.business_id)
      .eq('user_id', user.id)
      .eq('role', 'user')
      .gte('created_at', startOfDay.toISOString())
    if (countError) return reply({ error: 'Could not verify the usage limit. Try again shortly.' }, 503, origin)
    if ((count ?? 0) >= DAILY_CAP) {
      return reply({ error: `Daily AI limit reached (${DAILY_CAP} messages per user). Try again tomorrow.` }, 429, origin)
    }

    let endpoint: string
    try {
      endpoint = configuredEndpoint(maxkbBaseUrl, maxkbApplicationId)
    } catch {
      console.error('[maxkb-knowledge] Invalid endpoint configuration')
      return reply({ error: 'Knowledge assistant is not configured correctly.' }, 503, origin)
    }

    const started = Date.now()
    let upstream: Response
    try {
      upstream = await fetch(endpoint, {
        method: 'POST',
        redirect: 'error',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${maxkbApiKey}`,
        },
        body: JSON.stringify({
          model: 'default',
          stream: false,
          messages: [{ role: 'user', content: question }],
        }),
        signal: AbortSignal.timeout(25000),
      })
    } catch (error) {
      console.error('[maxkb-knowledge] Upstream request failed', error instanceof Error ? error.name : 'unknown')
      return reply({ error: 'The knowledge service is temporarily unavailable. Your question was not processed by Avenize.' }, 502, origin)
    }

    if (!upstream.ok) {
      // Never return upstream response bodies: they may contain infrastructure
      // details or sensitive configuration.
      console.error('[maxkb-knowledge] Upstream status', upstream.status)
      return reply({ error: 'The knowledge service could not answer right now.' }, 502, origin)
    }

    let payload: any
    try {
      const rawPayload = await readLimitedText(upstream, MAX_UPSTREAM_BYTES)
      payload = JSON.parse(rawPayload)
    } catch {
      return reply({ error: 'The knowledge service returned an unreadable or oversized response.' }, 502, origin)
    }
    const answer = payload?.choices?.[0]?.message?.content
    if (typeof answer !== 'string' || !answer.trim()) {
      return reply({ error: 'No answer was returned. Try asking in a different way.' }, 502, origin)
    }
    const safeAnswer = answer.trim().slice(0, MAX_ANSWER_LENGTH)
    const sources = Array.isArray(payload?.choices?.[0]?.message?.context)
      ? payload.choices[0].message.context.slice(0, 8).map((item: any) => ({
          title: typeof item?.title === 'string' ? item.title.slice(0, 200) : undefined,
          content: typeof item?.content === 'string' ? item.content.slice(0, 500) : undefined,
        }))
      : []
    // copilot_messages.sources is TEXT[], not JSONB. Store labels only there;
    // richer source metadata is returned to the caller when MaxKB provides it.
    const sourceLabels = sources
      .map((item: { title?: string }) => item.title ? `MaxKB document: ${item.title}` : '')
      .filter((label: string) => Boolean(label)) as string[]

    // This endpoint is explicitly document Q&A. It never runs tools or writes
    // to CRM/finance/HR/project records. Answers must still be treated as
    // untrusted text by clients; document text can contain prompt injection.
    const { error: logError } = await service.from('copilot_messages').insert([
      { business_id: staff.business_id, user_id: user.id, role: 'user', content: question, provider: 'maxkb', context_snapshot: { feature: 'maxkb-knowledge' } },
      { business_id: staff.business_id, user_id: user.id, role: 'assistant', content: safeAnswer, provider: 'maxkb', sources: sourceLabels, intent: 'document_knowledge', context_snapshot: { feature: 'maxkb-knowledge', duration_ms: Date.now() - started } },
    ])
    if (logError) {
      console.error('[maxkb-knowledge] Conversation log failed')
      return reply({ error: 'Could not safely save this conversation. Please try again.' }, 503, origin)
    }

    try {
      await service.rpc('emit_platform_activity', {
        p_event_type: 'ai.completed',
        p_feature: 'maxkb-knowledge',
        p_business_id: staff.business_id,
        p_result: 'completed',
        p_severity: 'info',
        p_service: 'edge-fn',
        p_correlation_id: null,
        p_payload: { provider: 'maxkb', duration_ms: Date.now() - started },
      })
    } catch {
      // Observability must not turn a successful knowledge answer into failure.
    }

    return reply({
      answer: safeAnswer,
      sources,
      provider: 'maxkb',
      assistant: 'Avenize Knowledge Assistant',
      notice: 'Document-based answer. Verify important policy or compliance decisions against the source document.',
    }, 200, origin)
  } catch (error) {
    console.error('[maxkb-knowledge] Request failed', error instanceof Error ? error.name : 'unknown')
    return reply({ error: 'Something went wrong. Please try again.' }, 500, origin)
  }
})
