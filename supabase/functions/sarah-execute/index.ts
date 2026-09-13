import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { executeSarahNode, type SarahExecutionAction } from '../_shared/sarah-execution.ts'

const H = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...H, 'Content-Type': 'application/json' } })

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: H })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500)

  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401)
  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })

  try {
    const { data: userData } = await client.auth.getUser()
    const user = userData?.user
    if (!user) return reply({ error: 'Unauthorized' }, 401)

    const { data: staff } = await client.from('staff').select('id,business_id').eq('user_id', user.id).eq('is_active', true).limit(1).maybeSingle()
    if (!staff?.business_id) return reply({ error: 'No active business membership.' }, 403)

    const body = await req.json().catch(() => null) as {
      question?: unknown
      permissions?: unknown
      node_id?: unknown
      action?: SarahExecutionAction
      approved?: unknown
    } | null
    const question = String(body?.question || '').trim()
    const nodeId = String(body?.node_id || '').trim()
    if (!question || !nodeId || !body?.action) return reply({ error: 'question, node_id and action are required.' }, 400)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400)

    const permissions = Array.isArray(body.permissions)
      ? body.permissions.filter((item): item is string => typeof item === 'string').slice(0, 100)
      : []

    // Rebuild the plan on the server. The client may request a node, but cannot
    // redefine its risk, dependencies or approval boundary.
    const plan = createSarahPlan({
      businessId: staff.business_id,
      userId: user.id,
      question,
      permissions,
      hasLiveData: true,
      dataSignals: ['authenticated business membership'],
    })

    const result = await executeSarahNode(
      client,
      staff.business_id,
      user.id,
      plan,
      nodeId,
      body.action,
      body.approved === true,
    )

    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan, result })
  } catch (error) {
    console.error('[sarah-execute]', error)
    return reply({ error: 'Unable to execute the Sarah plan.' }, 500)
  }
})
