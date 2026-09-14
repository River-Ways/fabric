import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { executeSarahNode, type SarahExecutionAction } from '../_shared/sarah-execution.ts'

const DEFAULT_ALLOWED_ORIGINS = new Set([
  'https://avenize.riverwayse.com',
  'http://localhost:3000',
  'http://127.0.0.1:3000',
])

const allowedOrigins = () => new Set(
  (Deno.env.get('AVENIZE_ALLOWED_ORIGINS') || '')
    .split(',')
    .map(value => value.trim())
    .filter(Boolean),
)

const cors = (req: Request): Record<string, string> => {
  const origin = req.headers.get('Origin')
  const configured = allowedOrigins()
  const isAllowed = origin ? (configured.size ? configured.has(origin) : DEFAULT_ALLOWED_ORIGINS.has(origin)) : false
  return {
    ...(isAllowed && origin ? { 'Access-Control-Allow-Origin': origin } : {}),
    'Access-Control-Allow-Headers': 'authorization, content-type, x-client-info, apikey',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    Vary: 'Origin',
  }
}

const reply = (body: unknown, status = 200, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

Deno.serve(async req => {
  const H = cors(req)
  if (req.method === 'OPTIONS') {
    if (req.headers.get('Origin') && !H['Access-Control-Allow-Origin']) return new Response('Forbidden origin', { status: 403, headers: H })
    return new Response('ok', { headers: H })
  }
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, H)
  if (req.headers.get('Origin') && !H['Access-Control-Allow-Origin']) return reply({ error: 'Forbidden origin' }, 403, H)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, H)

  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, H)

  // Sarah execution deliberately operates behind authenticated RLS. Keep the
  // transport client untyped here because the function is compiled independently
  // from the browser database type surface; executeSarahNode owns its bounded
  // operation contract and performs the final business_id scoping.
  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
  const db: any = client
  let claimedRunId: string | undefined

  try {
    const { data: u } = await db.auth.getUser()
    if (!u?.user) return reply({ error: 'Unauthorized' }, 401, H)

    const { data: staff } = await db
      .from('staff')
      .select('id,business_id')
      .eq('user_id', u.user.id)
      .eq('is_active', true)
      .limit(1)
      .maybeSingle()

    if (!staff?.business_id) return reply({ error: 'No active business membership.' }, 403, H)

    const b = await req.json().catch(() => null)
    const question = String(b?.question || '').trim()
    const nodeId = String(b?.node_id || '').trim()
    const runId = b?.run_id ? String(b.run_id) : undefined
    const action = b?.action as SarahExecutionAction | undefined

    if (!question || !nodeId || !action) return reply({ error: 'question, node_id and action are required.' }, 400, H)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400, H)

    const p = createSarahPlan({
      businessId: staff.business_id,
      userId: u.user.id,
      question,
      permissions: [],
      hasLiveData: true,
      dataSignals: ['authenticated business membership'],
    })
    const node = p.nodes.find(n => n.id === nodeId)
    if (!node) return reply({ error: 'Sarah plan node not found.' }, 400, H)

    const actionRisk = action.type === 'update_deal' ? 'medium' : node.risk
    const approvalRequired = node.requiresApproval || action.type === 'update_deal'
    if (approvalRequired && !runId) {
      return reply({
        assistant: 'Sarah',
        planner: 'avenize-native',
        plan: p,
        result: {
          nodeId,
          status: 'blocked',
          actionType: action.type,
          evidence: [],
          error: 'Authorized approval is required before this action can execute.',
        },
      }, 200, H)
    }

    const activeRunId = runId || await (async () => {
      const { data: newRun, error: createError } = await db.rpc('create_sarah_action_run', {
        p_business_id: staff.business_id,
        p_question: question,
        p_node_id: nodeId,
        p_action_type: action.type,
        p_action_payload: action,
        p_risk: actionRisk,
        p_approval_required: false,
      })
      if (createError) throw createError
      return String(newRun)
    })()

    const { error: claimError } = await db.rpc('claim_sarah_action', {
      p_run_id: activeRunId,
      p_action_payload: action,
    })
    if (claimError) throw claimError
    claimedRunId = activeRunId

    // claim_sarah_action is the authoritative approval/run binding check. Never
    // infer approval merely from client-supplied fields; only a successfully
    // claimed run may authorize a consequential node.
    const approvalVerified = approvalRequired
    const result = await executeSarahNode(db, staff.business_id, u.user.id, p, nodeId, action, approvalVerified)
    const evidence = Array.isArray(result.evidence) ? result.evidence : []
    const finalStatus = result.status === 'verified' ? 'verified' : 'failed'
    const { error: completeError } = await db.rpc('complete_sarah_action', {
      p_run_id: activeRunId,
      p_status: finalStatus,
      p_evidence: evidence,
      p_error: result.error || null,
    })
    if (completeError) throw completeError

    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan: p, result: { ...result, runId: activeRunId } }, 200, H)
  } catch (e) {
    if (claimedRunId) {
      await db.rpc('complete_sarah_action', {
        p_run_id: claimedRunId,
        p_status: 'failed',
        p_evidence: [],
        p_error: e instanceof Error ? e.message : 'Unable to execute Sarah action.',
      }).catch(() => {})
    }
    console.error('[sarah-execute]', e)
    return reply({ error: e instanceof Error ? e.message : 'Unable to execute the Sarah plan.' }, 400, H)
  }
})
