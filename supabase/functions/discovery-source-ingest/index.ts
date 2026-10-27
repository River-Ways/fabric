import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

type ProviderResult = {
  title: string
  url: string
  snippet: string
  position: number
}

const cors = {
  'Access-Control-Allow-Origin': 'https://app.avenize.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Vary': 'Origin',
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })

// Each ingest run issues up to 50 paid provider searches per business. Twelve
// runs per hour per business is far above the legitimate refresh cadence and
// bounds external provider spend if a client retries in a loop.
const INGEST_RUNS_PER_HOUR = 12

function resultContainsAvenize(r: ProviderResult) {
  return /\bavenize\b/i.test([r.title, r.url, r.snippet].join(' '))
}

async function searchSerper(query: string, key: string): Promise<ProviderResult[]> {
  const response = await fetch('https://google.serper.dev/search', {
    method: 'POST',
    headers: { 'X-API-KEY': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ q: query, num: 10 }),
  })
  const body = await response.json().catch(() => null)
  if (!response.ok) throw new Error('Discovery provider rejected the search request')
  return (body?.organic ?? []).slice(0, 10).map((r: any, i: number) => ({
    title: String(r?.title ?? ''),
    url: String(r?.link ?? ''),
    snippet: String(r?.snippet ?? ''),
    position: Number(r?.position ?? i + 1),
  })).filter((r: ProviderResult) => r.url)
}

async function searchTavily(query: string, key: string): Promise<ProviderResult[]> {
  const response = await fetch('https://api.tavily.com/search', {
    method: 'POST',
    headers: { 'Authorization': 'Bearer ' + key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ query, max_results: 10, search_depth: 'basic', include_answer: false }),
  })
  const body = await response.json().catch(() => null)
  if (!response.ok) throw new Error('Discovery provider rejected the search request')
  return (body?.results ?? []).slice(0, 10).map((r: any, i: number) => ({
    title: String(r?.title ?? ''),
    url: String(r?.url ?? ''),
    snippet: String(r?.content ?? ''),
    position: i + 1,
  })).filter((r: ProviderResult) => r.url)
}

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !anon || !service) return json({ error: 'Supabase runtime is not configured' }, 500)

  const auth = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!auth) return json({ error: 'Unauthorized' }, 401)

  const userClient = createClient(url, anon, { global: { headers: { Authorization: 'Bearer ' + auth } } })
  const admin = createClient(url, service)
  const { data: userData, error: userError } = await userClient.auth.getUser(auth)
  if (userError || !userData.user) return json({ error: 'Unauthorized' }, 401)

  const serper = Deno.env.get('SERPER_API_KEY')
  const tavily = Deno.env.get('TAVILY_API_KEY')
  if (!serper && !tavily) {
    return json({
      status: 'disabled',
      reason: 'No discovery search provider is configured',
      required_secret: 'SERPER_API_KEY or TAVILY_API_KEY',
      observations_recorded: 0,
    }, 503)
  }

  const { data: staff, error: staffError } = await admin
    .from('staff')
    .select('id,business_id')
    .eq('user_id', userData.user.id)
    .eq('active', true)
  if (staffError) return json({ error: 'Unable to resolve business membership' }, 500)

  const staffByBusiness = new Map<string, string>()
  for (const row of staff ?? []) {
    const businessId = String((row as { business_id?: unknown }).business_id ?? '')
    const staffId = String((row as { id?: unknown }).id ?? '')
    if (businessId && staffId) staffByBusiness.set(businessId, staffId)
  }
  const businessIds = [...staffByBusiness.keys()]
  if (!businessIds.length) return json({ status: 'ok', observations_recorded: 0, businesses: 0 })

  // Rate limit BEFORE any paid provider search. Every business the caller
  // belongs to is checked independently, so one tenant cannot consume another
  // tenant's allowance and a caller with no allowance left performs no search at
  // all. Counted in Postgres, so the limit holds across Worker instances.
  // Fail CLOSED: an unavailable limiter must not permit unbounded paid calls.
  const allowedBusinessIds: string[] = []
  for (const businessId of businessIds) {
    const { data: allowed, error: limitError } = await admin.rpc('check_edge_rate_limit', {
      p_identifier: businessId,
      p_action: 'discovery_source_ingest',
      p_max_attempts: INGEST_RUNS_PER_HOUR,
      p_window_seconds: 3600,
    })
    if (limitError) return json({ error: 'Rate limit unavailable' }, 503)
    if (allowed === true) allowedBusinessIds.push(businessId)
  }

  if (!allowedBusinessIds.length) {
    return new Response(JSON.stringify({ error: 'Discovery ingest rate limit exceeded' }), {
      status: 429,
      headers: { ...cors, 'Content-Type': 'application/json', 'Retry-After': '600' },
    })
  }

  const { data: targets, error: targetError } = await admin
    .from('discovery_targets')
    .select('id,business_id,query,cluster,kind,priority')
    .in('business_id', allowedBusinessIds)
    .eq('active', true)
    .order('priority', { ascending: false })
    .limit(50)
  if (targetError) return json({ error: 'Unable to load discovery targets' }, 500)

  const results: unknown[] = []
  for (const target of targets ?? []) {
    try {
      const found = serper
        ? await searchSerper(target.query, serper)
        : await searchTavily(target.query, tavily!)
      const avenize = found.find(resultContainsAvenize)
      const competitors = found
        .filter((r) => !resultContainsAvenize(r))
        .slice(0, 5)
        .map((r) => ({ name: r.title || r.url, url: r.url, position: r.position }))

      const { data: observationId, error: observationError } = await userClient.rpc('record_discovery_observation', {
        p_business_id: target.business_id,
        p_target_id: target.id,
        p_engine: serper ? 'google' : 'other',
        p_avenize_present: Boolean(avenize),
        p_avenize_cited: Boolean(avenize),
        p_citation_url: avenize?.url ?? null,
        p_position: avenize?.position ?? null,
        p_competitors: competitors,
        p_ai_statement: null,
        p_notes: JSON.stringify({
          provider: serper ? 'serper' : 'tavily',
          query: target.query,
          result_count: found.length,
          source_type: 'search_api',
        }),
        p_observed_by: staffByBusiness.get(target.business_id) ?? null,
        p_observed_at: new Date().toISOString(),
      })
      if (observationError) throw observationError
      results.push({ target_id: target.id, observation_id: observationId, avenize_present: Boolean(avenize), result_count: found.length })
    } catch (error) {
      results.push({ target_id: target.id, error: error instanceof Error ? error.message : 'Discovery check failed' })
    }
  }

  return json({
    status: 'ok',
    provider: serper ? 'serper' : 'tavily',
    targets_checked: results.length,
    observations_recorded: results.filter((r: any) => r.observation_id).length,
    results,
  })
})
