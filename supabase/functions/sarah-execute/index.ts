import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { executeSarahNode, type SarahExecutionAction } from '../_shared/sarah-execution.ts'
import { getCorsHeaders, isAllowedOrigin } from '../_shared/cors.ts'

const EXECUTION_RATE = 20
const reply = (body: unknown, status = 200, headers: Record<string, string> = {}) => new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } })

Deno.serve(async req => {
  const cors = getCorsHeaders(req)
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (!isAllowedOrigin(req)) return reply({ error: 'Origin not allowed' }, 403, cors)
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)
  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, cors)

  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
  const db: any = client
  let claimedRunId: string | undefined

  try {
    const { data: u } = await db.auth.getUser()
    if (!u?.user) return reply({ error: 'Unauthorized' }, 401, cors)
    const { data: staff } = await db.from('staff').select('id,business_id,role').eq('user_id', u.user.id).eq('is_active', true).limit(1).maybeSingle()
    if (!staff?.business_id) return reply({ error: 'No active business membership.' }, 403, cors)

    const since = new Date(Date.now() - 60_000).toISOString()
    const { count: recentExecutions, error: rateError } = await db.from('sarah_action_runs').select('id', { count: 'exact', head: true }).eq('requester_id', staff.id).gte('created_at', since)
    if (rateError) throw rateError
    if ((recentExecutions ?? 0) >= EXECUTION_RATE) return reply({ error: 'Sarah execution rate limit reached. Try again shortly.' }, 429, cors)

    const b = await req.json().catch(() => null)
    const question = String(b?.question || '').trim()
    const nodeId = String(b?.node_id || '').trim()
    const runId = b?.run_id ? String(b.run_id) : undefined
    const action = b?.action as SarahExecutionAction | undefined
    if (!question || !nodeId || !action) return reply({ error: 'question, node_id and action are required.' }, 400, cors)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400, cors)

    const p = createSarahPlan({ businessId: staff.business_id, userId: u.user.id, question, permissions: [], hasLiveData: true, dataSignals: ['authenticated business membership'] })
    const node = p.nodes.find(n => n.id === nodeId)
    if (!node) return reply({ error: 'Sarah plan node not found.' }, 400, cors)

    const actionRisk = action.type === 'update_deal' ? 'medium' : node.risk
    const approvalRequired = node.requiresApproval || action.type === 'update_deal'
    if (approvalRequired && !runId) return reply({ assistant: 'Sarah', planner: 'avenize-native', plan: p, result: { nodeId, status: 'blocked', actionType: action.type, evidence: [], error: 'Authorized approval is required before this action can execute.' } }, 200, cors)

    const activeRunId = runId || await (async () => {
      const { data: newRun, error: createError } = await db.rpc('create_sarah_action_run', { p_business_id: staff.business_id, p_question: question, p_node_id: nodeId, p_action_type: action.type, p_action_payload: action, p_risk: actionRisk, p_approval_required: false })
      if (createError) throw createError
      return String(newRun)
    })()

    const approvalVerified = Boolean(runId && approvalRequired)
    const { error: claimError } = await db.rpc('claim_sarah_action', { p_run_id: activeRunId, p_action_payload: action })
    if (claimError) throw claimError
    claimedRunId = activeRunId

    const result = await executeSarahNode(db, staff.business_id, u.user.id, staff.role || 'staff', p, nodeId, action, approvalVerified)
    const evidence = Array.isArray(result.evidence) ? result.evidence : []
    const finalStatus = result.status === 'verified' ? 'verified' : 'failed'
    const { error: completeError } = await db.rpc('complete_sarah_action', { p_run_id: activeRunId, p_status: finalStatus, p_evidence: evidence, p_error: result.error || null })
    if (completeError) throw completeError

    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan: p, result: { ...result, runId: activeRunId } }, 200, cors)
  } catch (e) {
    if (claimedRunId) await db.rpc('complete_sarah_action', { p_run_id: claimedRunId, p_status: 'failed', p_evidence: [], p_error: e instanceof Error ? e.message : 'Unable to execute Sarah action.' }).catch(() => {})
    console.error('[sarah-execute]', e)
    return reply({ error: e instanceof Error ? e.message : 'Unable to execute the Sarah plan.' }, 400, cors)
  }
})
