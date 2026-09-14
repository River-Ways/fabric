import { createClient } from "https://esm.sh/@supabase/supabase-js@2"
import { createSarahPlan } from "../_shared/sarah-orchestrator.ts"
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const reply = (body: unknown, status = 200, req?: Request) => {
  const headers = req ? getCorsHeaders(req) : getCorsHeaders(new Request('https://avenize.com'))
  return new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } })
}

Deno.serve(async (req) => {
  if (!isAllowedOrigin(req)) return reply({ error: 'Origin not allowed' }, 403, req)
  const cors = getCorsHeaders(req)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, req)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, req)
  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, req)
  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })

  try {
    const { data: userData } = await client.auth.getUser()
    const user = userData?.user
    if (!user) return reply({ error: 'Unauthorized' }, 401, req)
    const { data: staff } = await client.from('staff').select('id,business_id').eq('user_id', user.id).eq('is_active', true).limit(1).maybeSingle()
    if (!staff?.business_id) return reply({ error: 'No business membership.' }, 403, req)
    let body: { question?: unknown; permissions?: unknown }
    try { body = await req.json() } catch { return reply({ error: 'Invalid JSON' }, 400, req) }
    const question = String(body.question || '').trim()
    if (!question) return reply({ error: 'Ask Sarah what you want to accomplish.' }, 400, req)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400, req)
    const permissions = Array.isArray(body.permissions) ? body.permissions.filter((item): item is string => typeof item === 'string').slice(0, 100) : []
    const plan = createSarahPlan({ businessId: staff.business_id, userId: user.id, question, permissions, hasLiveData: true, dataSignals: ['authenticated business membership'] })
    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan }, 200, req)
  } catch (error) {
    console.error('[sarah-plan]', error)
    return reply({ error: 'Unable to create a Sarah plan.' }, 500, req)
  }
})
