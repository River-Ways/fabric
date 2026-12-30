import { createClient } from 'npm:@supabase/supabase-js@^2.111.0'
import { getCorsHeaders } from '../_shared/security.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { executeSarahNode, parseSarahExecutionAction } from '../_shared/sarah-execution.ts'
import type { SarahExecutionAction } from '../_shared/sarah-execution.ts'
import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'

const reply = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

Deno.serve(async req => {
  const cors = getCorsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)

  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, cors)

  // Sarah execution deliberately operates behind authenticated RLS. Keep the
  // transport client untyped here because the function is compiled independently
  // from the browser database type surface; executeSarahNode owns its bounded
  // operation contract and performs the final business_id scoping.
  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
  const db: any = client
  let claimedRunId: string | undefined

  try {
    const { data: u } = await db.auth.getUser()
    if (!u?.user) return reply({ error: 'Unauthorized' }, 401, cors)

    const { data: staffRows, error: staffError } = await db
      .from('staff').select('id,business_id').eq('user_id', u.user.id).eq('is_active', true)
    if (staffError) return reply({ error: 'Unable to resolve business membership.' }, 500, cors)
    const memberBusinessIds = [...new Set((staffRows || []).map((row: { business_id: string }) => row.business_id).filter(Boolean))]
    if (!memberBusinessIds.length) return reply({ error: 'No active business membership.' }, 403, cors)
    if (memberBusinessIds.length !== 1) return reply({ error: 'Multiple active business memberships found. Select a business first.' }, 409, cors)
    const staff = (staffRows || []).find((row: { business_id: string }) => row.business_id === memberBusinessIds[0])
    if (!staff?.business_id) return reply({ error: 'No active business membership.' }, 403, cors)

    const parsedBody = await parseStrictJsonObject(req)
    if (!parsedBody.ok) return reply({ error: parsedBody.error }, parsedBody.status, cors)
    const b = parsedBody.value
    if (rejectUnknownFields(b, ['question','node_id','run_id','action']).length) return reply({ error: 'Unknown request fields' }, 400, cors)
    const question = typeof b.question === 'string' ? b.question.trim() : ''
    const nodeId = typeof b.node_id === 'string' ? b.node_id.trim() : ''
    const runId = b.run_id === undefined ? undefined : typeof b.run_id === 'string' ? b.run_id.trim() : ''
    const parsedAction = parseSarahExecutionAction(b.action)
    if (!question || question.length > 2000 || !nodeId || !parsedAction.ok || (runId !== undefined && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(runId))) return reply({ error: 'Valid question, node_id and action are required.' }, 400, cors)
    const action: SarahExecutionAction = parsedAction.action

    const p = createSarahPlan({
      businessId: staff.business_id,
      userId: u.user.id,
      question,
      permissions: [],
      hasLiveData: true,
      dataSignals: ['authenticated business membership'],
    })
    const node = p.nodes.find(n => n.id === nodeId)
    if (!node) return reply({ error: 'Sarah plan node not found.' }, 400, cors)

    const actionRisk = action.type === 'update_deal' ? 'medium' : node.risk
    const approvalRequired = node.requiresApproval || action.type === 'update_deal'

    // A browser-supplied run_id is only a reference. Bind it to the authenticated
    // requester, business, node and action type before allowing execution to reach
    // the approval/claim state machine. The database claim remains authoritative.
    if (runId) {
      const { data: run, error: runError } = await db
        .from('sarah_action_runs')
        .select('id,business_id,requester_id,node_id,action_type,status,approval_required,expires_at')
        .eq('id', runId)
        .eq('business_id', staff.business_id)
        .eq('requester_id', staff.id)
        .maybeSingle()
      if (runError || !run) return reply({ error: 'Sarah action run not found.' }, 404, cors)
      if (run.node_id !== nodeId || run.action_type !== action.type) return reply({ error: 'Sarah action does not match the requested plan node.' }, 409, cors)
      if (run.expires_at && new Date(run.expires_at).getTime() <= Date.now()) return reply({ error: 'Sarah action has expired.' }, 409, cors)
      if (approvalRequired && (!run.approval_required || run.status !== 'approved')) return reply({ error: 'Authorized approval is required before this action can execute.' }, 403, cors)
      if (!approvalRequired && !['requested', 'approved'].includes(run.status)) return reply({ error: 'Sarah action is not executable.' }, 409, cors)
    }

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
      }, 200, cors)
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

    const approvalVerified = Boolean(runId && approvalRequired)
    const { error: claimError } = await db.rpc('claim_sarah_action', {
      p_run_id: activeRunId,
      p_action_payload: action,
    })
    if (claimError) throw claimError
    claimedRunId = activeRunId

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

    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan: p, result: { ...result, runId: activeRunId } }, 200, cors)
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
    return reply({ error: e instanceof Error ? e.message : 'Unable to execute the Sarah plan.' }, 400, cors)
  }
})
