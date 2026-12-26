import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { createClient } from 'npm:@supabase/supabase-js@2.112.3'
import { getCorsHeaders } from '../_shared/security.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { routeSarahSpecialist } from '../_shared/sarah-specialists.ts'
import { resolveSarahSkill } from '../_shared/sarah-skill-routing.ts'
import { deriveSarahActionPolicy } from '../_shared/sarah-policy.ts'
import { executeSarahNode, type SarahExecutionAction } from '../_shared/sarah-execution.ts'

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const reply = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

Deno.serve(async req => {
  const origin = req.headers.get('Origin')
  const cors = getCorsHeaders(origin)
  if (origin && cors['Access-Control-Allow-Origin'] !== origin) return reply({ error: 'Origin not allowed' }, 403, cors)
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !anon || !serviceRoleKey) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)

  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, cors)

  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
  const serviceClient = createClient(url, serviceRoleKey)
  const db: any = client
  let claimedRunId: string | undefined
  let actorUserId: string | undefined

  try {
    const { data: authData, error: authError } = await db.auth.getUser()
    if (authError || !authData?.user) return reply({ error: 'Unauthorized' }, 401, cors)
    actorUserId = authData.user.id

    const parsedBody = await parseStrictJsonObject(req)
    if (!parsedBody.ok) return reply({ error: parsedBody.error }, parsedBody.status, cors)
    const body = parsedBody.value
    if (rejectUnknownFields(body, ["business_id","question","node_id","run_id","action"]).length) return reply({ error: 'Unknown request fields' }, 400, cors)
    const businessId = String(body?.business_id || '').trim()
    const question = String(body?.question || '').trim()
    const nodeId = String(body?.node_id || '').trim()
    const runId = body?.run_id ? String(body.run_id) : undefined
    const action = body?.action as SarahExecutionAction | undefined

    if (!UUID_RE.test(businessId)) return reply({ error: 'A valid business_id is required.' }, 400, cors)
    if (!question || !nodeId || !action) return reply({ error: 'question, node_id and action are required.' }, 400, cors)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400, cors)
    if (runId && !UUID_RE.test(runId)) return reply({ error: 'Invalid action run identifier.' }, 400, cors)

    const { data: staff, error: staffError } = await db
      .from('staff')
      .select('id,business_id,role')
      .eq('user_id', authData.user.id)
      .eq('business_id', businessId)
      .eq('is_active', true)
      .maybeSingle()
    if (staffError || !staff?.id) return reply({ error: 'You do not have an active membership in the selected business.' }, 403, cors)

    const specialist = routeSarahSpecialist(question)
    const skill = await resolveSarahSkill(db, businessId, specialist, question)
    if (!skill.allowedTools.includes(action.type)) {
      return reply({ error: 'This Sarah skill is not authorized to use the requested tool.' }, 403, cors)
    }

    const plan = createSarahPlan({
      businessId,
      userId: authData.user.id,
      question,
      permissions: [],
      hasLiveData: true,
      dataSignals: ['authenticated membership in the selected business'],
      skill,
    })
    const node = plan.nodes.find(n => n.id === nodeId)
    if (!node) return reply({ error: 'Sarah plan node not found.' }, 400, cors)
    if (!node.action) return reply({ error: 'This Sarah plan node is not executable.' }, 400, cors)

    const policy = deriveSarahActionPolicy({
      question,
      actionType: action.type,
      nodeRisk: node.risk,
      skillRisk: skill.risk,
      skillApprovalRequired: skill.approvalRequired,
      specialist,
    })
    if (policy.blocked) return reply({ error: 'This action is blocked by Avenize risk policy and cannot be approved for execution.' }, 403, cors)
    const approvalRequired = policy.requiresApproval

    // A browser-supplied run_id is only a reference. Bind it to the authenticated
    // requester, explicit business, node, action, risk and approval policy.
    if (runId) {
      const { data: run, error: runError } = await db
        .from('sarah_action_runs')
        .select('id,business_id,requester_id,node_id,action_type,status,approval_required,risk,expires_at')
        .eq('id', runId)
        .eq('business_id', businessId)
        .eq('requester_id', staff.id)
        .maybeSingle()
      if (runError || !run) return reply({ error: 'Sarah action run not found.' }, 404, cors)
      if (run.node_id !== nodeId || run.action_type !== action.type) return reply({ error: 'Sarah action does not match the requested plan node.' }, 409, cors)
      if (run.risk !== policy.risk || run.approval_required !== approvalRequired) return reply({ error: 'Sarah action risk or approval policy changed. Request a new review.' }, 409, cors)
      if (run.expires_at && new Date(run.expires_at).getTime() <= Date.now()) return reply({ error: 'Sarah action has expired.' }, 409, cors)
      if (approvalRequired && run.status !== 'approved') return reply({ error: 'Authorized approval is required before this action can execute.' }, 403, cors)
      if (!approvalRequired && !['requested', 'approved'].includes(run.status)) return reply({ error: 'Sarah action is not executable.' }, 409, cors)
    }

    if (approvalRequired && !runId) {
      return reply({
        assistant: 'Sarah',
        planner: 'avenize-native',
        plan,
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
      const { data: newRun, error: createError } = await serviceClient.rpc('create_sarah_action_run', {
        p_business_id: businessId,
        p_requester_user_id: authData.user.id,
        p_question: question,
        p_node_id: nodeId,
        p_action_type: action.type,
        p_action_payload: action,
        p_risk: policy.risk,
        p_approval_required: false,
      })
      if (createError) throw createError
      return String(newRun)
    })()

    const approvalVerified = Boolean(runId && approvalRequired)
    const { error: claimError } = await serviceClient.rpc('claim_sarah_action', {
      p_run_id: activeRunId,
      p_actor_user_id: authData.user.id,
      p_action_payload: action,
    })
    if (claimError) throw claimError
    claimedRunId = activeRunId

    const result = await executeSarahNode(
      db,
      businessId,
      authData.user.id,
      plan,
      nodeId,
      action,
      approvalVerified,
      skill.allowedTools,
    )
    const dbEvidence = result.status === 'completed'
      ? [{ kind: 'database_record', action: result.action, record_id: result.recordId ?? null, summary: result.summary }]
      : []
    const finalStatus = result.status === 'completed' ? 'verified' : 'failed'
    const responseEvidence = result.status === 'completed'
      ? [result.summary, ...(result.recordId ? [`Record: ${result.recordId}`] : [])]
      : []
    const { error: completeError } = await serviceClient.rpc('complete_sarah_action', {
      p_run_id: activeRunId,
      p_actor_user_id: authData.user.id,
      p_status: finalStatus,
      p_evidence: dbEvidence,
      p_error: result.status === 'completed' ? null : (result.error || result.summary),
    })
    if (completeError) throw completeError

    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan, result: { ...result, status: finalStatus, runId: activeRunId, evidence: responseEvidence } }, 200, cors)
  } catch (error) {
    if (claimedRunId) {
      const { error: completionError } = await serviceClient.rpc('complete_sarah_action', {
        p_run_id: claimedRunId,
        p_actor_user_id: actorUserId,
        p_status: 'failed',
        p_evidence: [],
        p_error: error instanceof Error ? error.message : 'Unable to execute Sarah action.',
      })
      if (completionError) console.error('[sarah-execute] could not persist failure state:', completionError)
    }
    console.error('[sarah-execute]', error)
    return reply({ error: error instanceof Error ? error.message : 'Unable to execute the Sarah plan.' }, 400, cors)
  }
})
