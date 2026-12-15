import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { getCorsHeaders } from '../_shared/security.ts'
import { readBoundedRequestBody } from '../_shared/boundedRequest.ts'
import { resolveSelectedBusinessMembership } from '../_shared/businessMemoryMembership.ts'

const MODEL = '@cf/baai/bge-m3'
const EMBEDDING_DIMENSIONS = 1024
const MAX_CONTENT_CHARS = 12000
const MAX_QUERY_CHARS = 2000
const ALLOWED_ORIGINS = new Set([
  'https://avenize.com',
  'https://www.avenize.com',
  'https://app.avenize.com',
])

type JsonRecord = Record<string, unknown>

const json = (body: JsonRecord, status = 200, origin?: string | null) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...getCorsHeaders(origin), 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })

function isRecord(value: unknown): value is JsonRecord {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function validUuid(value: unknown): value is string {
  return typeof value === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
}

function cleanText(value: unknown, max: number): string {
  if (typeof value !== 'string') return ''
  return value.normalize('NFKC').replace(/\u0000/g, '').trim().slice(0, max)
}


async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, '0')).join('')
}

/** Stable per-user UUID prevents two tenant members colliding on a caller-chosen note ID. */
async function ownerScopedSourceId(sourceId: string, userId: string): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(`avenize-business-memory:${userId}:${sourceId.toLowerCase()}`),
  ))
  const bytes = digest.slice(0, 16)
  bytes[6] = (bytes[6] & 0x0f) | 0x50
  bytes[8] = (bytes[8] & 0x3f) | 0x80
  const hex = [...bytes].map((byte) => byte.toString(16).padStart(2, '0')).join('')
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`
}

function getEmbedding(payload: unknown): number[] {
  if (!isRecord(payload) || !isRecord(payload.result)) throw new Error('Embedding provider returned an invalid response.')
  const data = payload.result.data
  const vector = Array.isArray(data) && Array.isArray(data[0]) ? data[0] : data
  if (!Array.isArray(vector) || vector.length !== EMBEDDING_DIMENSIONS) {
    throw new Error('Embedding provider returned an unexpected vector dimension.')
  }
  const values = vector.map(Number)
  if (values.some((value) => !Number.isFinite(value))) throw new Error('Embedding provider returned non-finite vector values.')
  return values
}

async function embed(text: string): Promise<number[]> {
  const accountId = Deno.env.get('CF_ACCOUNT_ID')
  const apiToken = Deno.env.get('CF_API_TOKEN')
  if (!accountId || !apiToken) throw new Error('Business memory embedding provider is not configured.')
  const response = await fetch(
    `https://api.cloudflare.com/client/v4/accounts/${accountId}/ai/run/${MODEL}`,
    {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text: [text] }),
      signal: AbortSignal.timeout(20000),
    },
  )
  if (!response.ok) {
    // Never return provider response bodies; they may contain operational details.
    throw new Error(`Embedding provider request failed (HTTP ${response.status}).`)
  }
  return getEmbedding(await response.json())
}

Deno.serve(async (request) => {
  const origin = request.headers.get('Origin')
  if (origin && !ALLOWED_ORIGINS.has(origin)) return json({ error: 'Origin not allowed.' }, 403, origin)
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: getCorsHeaders(origin) })
  if (request.method !== 'POST') return json({ error: 'Method not allowed.' }, 405, origin)
  const declaredLength = Number(request.headers.get('Content-Length') || 0)
  if (declaredLength > 50000) return json({ error: 'Request body is too large.' }, 413, origin)

  const supabaseUrl = Deno.env.get('SUPABASE_URL')
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY')
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return json({ error: 'Business memory service is not configured.' }, 503, origin)
  }

  const authorization = request.headers.get('Authorization') || ''
  const jwt = authorization.match(/^Bearer\s+(.+)$/i)?.[1]
  if (!jwt) return json({ error: 'Unauthorized.' }, 401, origin)

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  })
  const { data: authData, error: authError } = await userClient.auth.getUser(jwt)
  if (authError || !authData.user) return json({ error: 'Unauthorized.' }, 401, origin)

  let body: unknown
  try {
    const rawBody = await readBoundedRequestBody(request, 50000)
    body = JSON.parse(rawBody)
  } catch (error) {
    if (error instanceof Error && error.message === 'BODY_TOO_LARGE') {
      return json({ error: 'Request body is too large.' }, 413, origin)
    }
    return json({ error: 'A valid JSON request is required.' }, 400, origin)
  }
  if (!isRecord(body) || typeof body.operation !== 'string') {
    return json({ error: 'An operation is required.' }, 400, origin)
  }
  if (!validUuid(body.business_id)) {
    return json({ error: 'Select an active business before using Business Memory.' }, 400, origin)
  }

  const { data: accessibleRows, error: accessError } = await userClient.rpc('get_current_accessible_businesses')
  if (accessError) return json({ error: 'Unable to resolve accessible businesses.' }, 500, origin)
  const { data: staffRows, error: staffError } = await userClient
    .from('staff')
    .select('id,business_id,active,is_active')
    .eq('user_id', authData.user.id)
    .eq('business_id', body.business_id)
  if (staffError) return json({ error: 'Unable to resolve selected business membership.' }, 500, origin)

  const membership = resolveSelectedBusinessMembership(accessibleRows, staffRows, body.business_id)
  if (!('staff' in membership)) {
    const messages = {
      BUSINESS_SELECTION_REQUIRED: 'Select an active business before using Business Memory.',
      BUSINESS_NOT_ACCESSIBLE: 'You do not have access to the selected business.',
      DIRECT_MEMBERSHIP_REQUIRED: 'Business Memory requires a direct active staff membership in the selected business.',
      AMBIGUOUS_MEMBERSHIP: 'Multiple active staff memberships exist for the selected business; access is blocked.',
    } as const
    return json({ error: messages[membership.error] }, membership.status, origin)
  }
  const staff = membership.staff

  try {
    const limits: Record<string, number> = {
      index_manual_note: 10,
      search: 60,
      delete_manual_note: 20,
      reindex_my_pending_notes: 2,
    }
    const operationLimit = limits[body.operation]
    if (!operationLimit) return json({ error: 'Unsupported operation.' }, 400, origin)
    const limiterClient = createClient(supabaseUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const { data: allowed, error: rateLimitError } = await limiterClient.rpc('consume_business_memory_rate_limit', {
      p_user_id: authData.user.id,
      p_operation: body.operation,
      p_limit: operationLimit,
      p_window_seconds: 60,
    })
    if (rateLimitError) throw rateLimitError
    if (allowed !== true) {
      return json({ error: 'Business memory request limit reached. Please try again shortly.' }, 429, origin)
    }
    if (body.operation === 'reindex_my_pending_notes') {
      if (!Deno.env.get('CF_ACCOUNT_ID') || !Deno.env.get('CF_API_TOKEN')) {
        return json({ error: 'Semantic indexing is not configured. Keyword search remains available.' }, 503, origin)
      }
      const serviceClient = createClient(supabaseUrl, serviceKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      })
      const { data: pending, error: pendingError } = await serviceClient
        .from('business_knowledge_chunks')
        .select('id,title,content,metadata')
        .eq('business_id', staff.business_id)
        .eq('created_by', authData.user.id)
        .eq('source_type', 'manual_note')
        .eq('embedding_model', MODEL)
        .is('embedding', null)
        .order('updated_at', { ascending: true })
        .limit(10)
      if (pendingError) throw pendingError

      let reindexed = 0
      let failed = 0
      for (const note of pending ?? []) {
        if (!isRecord(note) || !validUuid(note.id) || typeof note.content !== 'string') continue
        try {
          const vector = await embed(`${typeof note.title === 'string' ? note.title : ''}\n\n${note.content}`)
          const metadata = isRecord(note.metadata) ? note.metadata : {}
          const { data: updated, error: updateError } = await serviceClient
            .from('business_knowledge_chunks')
            .update({
              embedding: `[${vector.join(',')}]`,
              embedding_version: 1,
              metadata: { ...metadata, embedding_status: 'ready' },
              updated_at: new Date().toISOString(),
            })
            .eq('id', note.id)
            .eq('business_id', staff.business_id)
            .eq('created_by', authData.user.id)
            .select('id')
            .maybeSingle()
          if (updateError) throw updateError
          if (!updated) throw new Error('Pending note no longer exists or is not owned by this user.')
          reindexed += 1
        } catch {
          failed += 1
        }
      }

      const { count: remaining, error: countError } = await serviceClient
        .from('business_knowledge_chunks')
        .select('id', { count: 'exact', head: true })
        .eq('business_id', staff.business_id)
        .eq('created_by', authData.user.id)
        .eq('source_type', 'manual_note')
        .eq('embedding_model', MODEL)
        .is('embedding', null)
      if (countError) throw countError
      return json({ success: true, reindexed, failed, remaining_pending: remaining ?? 0 }, 200, origin)
    }

    if (body.operation === 'index_manual_note') {
      const sourceId = body.source_id
      const title = cleanText(body.title, 180)
      const content = cleanText(body.content, MAX_CONTENT_CHARS)
      if (!validUuid(sourceId) || !title || content.length < 20) {
        return json({ error: 'source_id must be a UUID; title and at least 20 characters of content are required.' }, 400, origin)
      }
      // Manual notes are explicitly user-submitted business knowledge. They are
      // not silently sourced from payroll, HR, finance, or private documents.
      let vector: number[] | null = null
      if (Deno.env.get('CF_ACCOUNT_ID') && Deno.env.get('CF_API_TOKEN')) {
        try { vector = await embed(`${title}\n\n${content}`) }
        catch { console.warn('[business-memory] embedding unavailable; saved note will use text search fallback') }
      }
      const contentHash = await sha256(content)
      const scopedSourceId = await ownerScopedSourceId(sourceId, authData.user.id)
      const serviceClient = createClient(supabaseUrl, serviceKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      })
      const { data: existing, error: existingError } = await serviceClient
        .from('business_knowledge_chunks')
        .select('created_by')
        .eq('business_id', staff.business_id)
        .eq('source_type', 'manual_note')
        .eq('source_id', scopedSourceId)
        .eq('chunk_index', 0)
        .eq('embedding_model', MODEL)
        .maybeSingle()
      if (existingError) throw existingError
      if (existing && existing.created_by !== authData.user.id) {
        return json({ error: 'Only the note creator can replace this business-memory item.' }, 403, origin)
      }
      const { data, error } = await serviceClient
        .from('business_knowledge_chunks')
        .upsert({
          business_id: staff.business_id,
          source_type: 'manual_note',
          source_id: scopedSourceId,
          chunk_index: 0,
          title,
          content,
          content_hash: contentHash,
          embedding: vector ? `[${vector.join(',')}]` : null,
          embedding_model: MODEL,
          embedding_version: 1,
          created_by: authData.user.id,
          metadata: { client_source_id: sourceId, visibility: 'business', embedding_status: vector ? 'ready' : 'pending' },
          updated_at: new Date().toISOString(),
        }, { onConflict: 'business_id,source_type,source_id,chunk_index,embedding_model' })
        .select('id,source_type,source_id,title,updated_at')
        .single()
      if (error) throw error
      return json({ success: true, item: { ...data, source_id: sourceId } }, 200, origin)
    }

    if (body.operation === 'delete_manual_note') {
      const sourceId = body.source_id
      if (!validUuid(sourceId)) return json({ error: 'source_id must be a UUID.' }, 400, origin)
      const scopedSourceId = await ownerScopedSourceId(sourceId, authData.user.id)
      const serviceClient = createClient(supabaseUrl, serviceKey, {
        auth: { persistSession: false, autoRefreshToken: false },
      })
      const { data: existing, error: existingError } = await serviceClient
        .from('business_knowledge_chunks')
        .select('created_by')
        .eq('business_id', staff.business_id)
        .eq('source_type', 'manual_note')
        .eq('source_id', scopedSourceId)
        .eq('chunk_index', 0)
        .eq('embedding_model', MODEL)
        .maybeSingle()
      if (existingError) throw existingError
      if (!existing) return json({ success: true, deleted: false }, 200, origin)
      if (existing.created_by !== authData.user.id) {
        return json({ error: 'Only the note creator can delete this business-memory item.' }, 403, origin)
      }
      const { error } = await serviceClient
        .from('business_knowledge_chunks')
        .delete()
        .eq('business_id', staff.business_id)
        .eq('source_type', 'manual_note')
        .eq('source_id', scopedSourceId)
        .eq('chunk_index', 0)
        .eq('embedding_model', MODEL)
      if (error) throw error
      return json({ success: true, deleted: true }, 200, origin)
    }

    if (body.operation === 'search') {
      const query = cleanText(body.query, MAX_QUERY_CHARS)
      if (query.length < 3) return json({ error: 'Search query must contain at least 3 characters.' }, 400, origin)
      const requestedCount = Number(body.limit ?? 8)
      const matchCount = Number.isInteger(requestedCount) ? Math.min(Math.max(requestedCount, 1), 20) : 8
      let semanticData: JsonRecord[] = []
      if (Deno.env.get('CF_ACCOUNT_ID') && Deno.env.get('CF_API_TOKEN')) {
        try {
          const vector = await embed(query)
          const semantic = await userClient.rpc('search_business_knowledge_chunks', {
            p_business_id: staff.business_id,
            p_query_embedding: `[${vector.join(',')}]`,
            p_match_threshold: 0.15,
            p_match_count: matchCount,
          })
          if (!semantic.error && Array.isArray(semantic.data)) {
            semanticData = semantic.data.filter(isRecord).map((item) => ({ ...item, match_mode: 'semantic' }))
          }
        } catch {
          // Full-text search remains available if embeddings are unavailable.
        }
      }

      const textual = await userClient.rpc('search_business_knowledge_chunks_text', {
        p_business_id: staff.business_id,
        p_query: query,
        p_match_count: matchCount,
      })
      if (textual.error && semanticData.length === 0) throw textual.error
      const textData = Array.isArray(textual.data)
        ? textual.data.filter(isRecord).map((item) => ({ ...item, match_mode: 'text' }))
        : []
      const merged: JsonRecord[] = []
      const seen = new Set<string>()
      for (const item of [...semanticData, ...textData]) {
        const key = typeof item.chunk_id === 'string' ? item.chunk_id : JSON.stringify(item)
        if (seen.has(key)) continue
        seen.add(key)
        merged.push(item)
      }
      const data = merged.slice(0, matchCount)
      const searchMode: 'semantic' | 'text' | 'mixed' =
        semanticData.length > 0 ? (textData.length > 0 ? 'mixed' : 'semantic') : 'text'
      const results = data.map((item: unknown) => {
        if (!isRecord(item)) return item
        const metadata = isRecord(item.metadata) ? item.metadata : {}
        return {
          ...item,
          source_id: typeof metadata.client_source_id === 'string' ? metadata.client_source_id : item.source_id,
          metadata: Object.fromEntries(Object.entries(metadata).filter(([key]) => key !== 'client_source_id')),
        }
      })
      return json({ success: true, search_mode: searchMode, results }, 200, origin)
    }

    return json({ error: 'Unsupported operation.' }, 400, origin)
  } catch (error) {
    console.error('[business-memory]', error instanceof Error ? error.message : 'unknown error')
    return json({ error: 'Business memory request could not be completed.' }, 502, origin)
  }
})
