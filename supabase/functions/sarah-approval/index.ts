import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { createClient } from 'npm:@supabase/supabase-js@2.112.3'
import { getCorsHeaders } from '../_shared/security.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { routeSarahSpecialist } from '../_shared/sarah-specialists.ts'
import { resolveSarahSkill } from '../_shared/sarah-skill-routing.ts'
import { deriveSarahActionPolicy } from '../_shared/sarah-policy.ts'
import { validateSarahActionPayload, type SarahExecutionAction } from '../_shared/sarah-execution.ts'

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

  try {
    const { data: authData, error: authError } = await client.auth.getUser()
    if (authError || !authData?.user) return reply({ error: 'Unauthorized' }, 401, cors)
    const parsedBody = await parseStrictJsonObject(req)
    if (!parsedBody.ok) return reply({ error: parsedBody.error }, parsedBody.status, cors)
    const body = parsedBody.value
    if (rejectUnknownFields(body, ["operation","run_id","reason","business_id","question","node_id","action"]).length) return reply({ error: 'Unknown request fields' }, 400, cors)
    const operation = String(body?.operation || '')

    if (operation === 'approve' || operation === 'reject') {
      const runId = String(body?.run_id || '').trim()
      if (!UUID_RE.test(runId)) return reply({ error: 'A valid run_id is required.' }, 400, cors)
      if (operation === 'approve') {
        const { data, error } = await client.rpc('approve_sarah_action', { p_run_id: runId })
        if (error) throw error
        const row = Array.isArray(data) ? data[0] : data
        return reply({ runId: row?.run_id || runId, status: row?.status || 'approved', approverId: row?.approver_id })
      }
      const reason = body?.reason ? String(body.reason).trim().slice(0, 500) : null
      const { data, error } = await client.rpc('reject_sarah_action', { p_run_id: runId, p_reason: reason })
      if (error) throw error
      const row = Array.isArray(data) ? data[0] : data
      return reply({ runId: row?.run_id || runId, status: row?.status || 'rejected', approverId: row?.approver_id })
    }

    if (operation !== 'request') return reply({ error: 'Unknown operation.' }, 400, cors)

    const businessId = String(body?.business_id || '').trim()
    const question = String(body?.question || '').trim()
    const nodeId = String(body?.node_id || '').trim()
    const action = body?.action as SarahExecutionAction | undefined
    if (!UUID_RE.test(businessId)) return reply({ error: 'A valid business_id is required.' }, 400, cors)
    if (!question || question.length > 2000 || !nodeId || !action) return reply({ error: 'business_id, question, node_id and action are required; question must be 2,000 characters or fewer.' }, 400, cors)

    const validationError = validateSarahActionPayload(action)
    if (validationError) return reply({ error: validationError }, 400, cors)

    const { data: staff, error: staffError } = await client
      .from('staff').select('id,business_id')
      .eq('user_id', authData.user.id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
    if (staffError || !staff?.id) return reply({ error: 'You do not have an active membership in the selected business.' }, 403, cors)

    const specialist = routeSarahSpecialist(question)
    const skill = await resolveSarahSkill(client, businessId, specialist, question)
    if (!skill.allowedTools.includes(action.type)) return reply({ error: 'This Sarah skill is not authorized to use the requested tool.' }, 403, cors)

    const plan = createSarahPlan({
      businessId,
      userId: authData.user.id,
      question,
      permissions: [],
      hasLiveData: true,
      dataSignals: ['authenticated membership in the selected business'],
      skill,
    })
    const node = plan.nodes.find(item => item.id === nodeId)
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
    if (!policy.requiresApproval) return reply({ error: 'This action does not require approval; use the normal execution path.' }, 400, cors)

    const { data: runId, error } = await serviceClient.rpc('create_sarah_action_run', {
      p_business_id: businessId,
      p_requester_user_id: authData.user.id,
      p_question: question,
      p_node_id: nodeId,
      p_action_type: action.type,
      p_action_payload: action,
      p_risk: policy.risk,
      p_approval_required: true,
    })
    if (error) throw error

    const intent = {
      actionType: action.type,
      target: action.type === 'create_task' ? 'task' : action.type === 'send_notification' ? 'notification' : 'deal',
      affectedObject: action.type === 'create_task' ? action.title : action.type === 'send_notification' ? action.user_id : action.deal_id,
      requestedChange: question,
      risk: policy.risk,
      requiresApproval: true,
      missingFields: [],
      rationale: skill.verification,
      consequence: 'The requested change will be executed only after an authorized business approver accepts it.',
      affects: 'Only records in the selected business are in scope.',
    }
    return reply({ runId, status: 'awaiting_approval', intent, expiresAt: new Date(Date.now() + 30 * 60 * 1000).toISOString() })
  } catch (error) {
    console.error('[sarah-approval]', error)
    return reply({ error: error instanceof Error ? error.message : 'Unable to process Sarah approval.' }, 400, cors)
  }
})
