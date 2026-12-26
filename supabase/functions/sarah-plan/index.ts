import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { createClient } from 'npm:@supabase/supabase-js@2.112.3'
import { getCorsHeaders } from '../_shared/security.ts'
import { evaluateNativeChoice } from '../_shared/native-decision.ts'
import { routeSarahSpecialist } from '../_shared/sarah-specialists.ts'
import { resolveSarahSkill } from '../_shared/sarah-skill-routing.ts'
import type { SarahRisk } from '../_shared/sarah-orchestrator.ts'

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const RISK_RANK: Record<SarahRisk, number> = { low: 0, medium: 1, high: 2, critical: 3 }
const reply = (body: unknown, status = 200, headers: Record<string, string> = getCorsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })
const hasAny = (value: string, terms: string[]) => terms.some(term => value.includes(term))

function memoryContext(rows: any[]) {
  return rows.map(memory => {
    const value = memory.object_text ?? memory.object_id ?? 'unknown'
    return `[${memory.source_type}] ${memory.subject_type}${memory.subject_id ? ':' + memory.subject_id : ''} — ${memory.predicate}: ${value} (confidence ${memory.confidence})`
  })
}

Deno.serve(async req => {
  const origin = req.headers.get('Origin')
  const cors = getCorsHeaders(origin)
  if (origin && cors['Access-Control-Allow-Origin'] !== origin) return reply({ error: 'Origin not allowed' }, 403, cors)
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)
  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, cors)

  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })
  try {
    const { data: authData, error: authError } = await client.auth.getUser()
    if (authError || !authData?.user) return reply({ error: 'Unauthorized' }, 401, cors)

    const parsedBody = await parseStrictJsonObject(req)
    if (!parsedBody.ok) return reply({ error: parsedBody.error }, parsedBody.status, cors)
    const body = parsedBody.value
    if (rejectUnknownFields(body, ["business_id","question"]).length) return reply({ error: 'Unknown request fields' }, 400, cors)
    const businessId = String(body?.business_id || '').trim()
    const question = String(body?.question || '').trim()
    if (!UUID_RE.test(businessId)) return reply({ error: 'A valid business_id is required.' }, 400, cors)
    if (!question) return reply({ error: 'Ask Sarah what you want to accomplish.' }, 400, cors)
    if (question.length > 2000) return reply({ error: 'Question too long.' }, 400, cors)

    const { data: staff, error: staffError } = await client
      .from('staff').select('id,business_id')
      .eq('user_id', authData.user.id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
    if (staffError || !staff?.id) return reply({ error: 'You do not have an active membership in the selected business.' }, 403, cors)

    const q = question.toLowerCase()
    const specialist = routeSarahSpecialist(question)
    const skill = await resolveSarahSkill(client, businessId, specialist, question)
    const terms = q.split(/[^a-z0-9]+/).filter(Boolean).slice(0, 8)
    let memoryQuery: any = client.from('ai_memory_entries')
      .select('id,subject_type,subject_id,predicate,object_text,object_id,source_type,source_id,confidence,valid_from,valid_to,metadata,created_at')
      .eq('business_id', businessId).is('deleted_at', null)
      .order('created_at', { ascending: false }).limit(20)
    if (terms.length) memoryQuery = memoryQuery.or(terms.map((term: string) => `predicate.ilike.%${term}%,object_text.ilike.%${term}%`).join(','))
    const { data: memories, error: memoryError } = await memoryQuery
    if (memoryError) return reply({ error: 'Authorized business memory could not be retrieved.' }, 503, cors)

    const isInvestigation = hasAny(q, ['why', 'risk', 'problem', 'fall', 'dropped', 'declined', 'investigate', 'what is happening'])
    const isAction = hasAny(q, ['create', 'send', 'update', 'assign', 'approve', 'close', 'refund', 'schedule', 'change', 'fix'])
    const mode = isAction ? 'execute' : specialist === 'customer-service' ? 'support' : isInvestigation ? 'investigate' : 'answer'
    const questionRisk = (hasAny(q, ['refund', 'payment', 'approve', 'delete', 'permission', 'close']) ? 'high' : isAction ? 'medium' : 'low') as SarahRisk
    const risk = RISK_RANK[skill.risk] > RISK_RANK[questionRisk] ? skill.risk : questionRisk
    const nativeDecision = evaluateNativeChoice({
      question,
      mode,
      specialist,
      deterministic_risk: risk,
      is_state_changing_action: isAction,
    })
    const nativeRequiresReview = Boolean(isAction && ['review', 'block'].includes(nativeDecision.choice) && nativeDecision.confidence >= 0.75)

    const delegation = {
      specialist,
      objective: question,
      allowedInputs: ['verified user intent', 'minimum relevant Avenize business data', 'authorized business context'],
      expectedOutput: specialist === 'platform' ? 'browser UI/imagery findings and verification evidence' : 'evidence-backed specialist findings',
      evidenceRequired: ['source record, metric, or browser evidence for every material claim'],
      forbiddenActions: ['invent facts', 'expand scope', 'bypass Avenize permissions'],
      allowedTools: skill.allowedTools,
    }
    const nodes: any[] = [
      { id: 'understand', objective: 'Classify the request and identify the business outcome.', inputs: ['user request', 'user permissions', 'relevant memory'], output: 'intent and success criteria', risk: 'low', requiresApproval: false, dependsOn: [], verification: 'intent is explicit and actionable' },
      { id: 'check-data', objective: 'Retrieve only live Avenize data required for the objective.', inputs: ['intent', 'business context', 'relevant memory'], output: 'facts and source references', risk: 'low', requiresApproval: false, dependsOn: ['understand'], verification: 'facts come from an accessible Avenize system of record' },
      { id: 'delegate', objective: `Delegate bounded analysis to the ${specialist} specialist using the selected skill.`, inputs: ['verified intent', 'minimum relevant live data', 'authorized memory', 'selected skill'], output: delegation.expectedOutput, risk: 'low', requiresApproval: false, dependsOn: ['check-data'], verification: skill.verification, specialist },
    ]
    if (specialist === 'platform' && skill.slug === 'chrome-product-review') {
      nodes.push({ id: 'browser-review', objective: 'Inspect the rendered Avenize experience in Chrome and collect evidence for UI, imagery, responsiveness, accessibility, and visual consistency.', inputs: ['target route or URL', 'selected review mode', 'rendered interface', 'viewport states'], output: 'browser findings, screenshots/state evidence, and passed checks', risk: 'low', requiresApproval: false, dependsOn: ['delegate'], verification: skill.verification, specialist: 'platform' })
    }
    if (mode === 'investigate') {
      nodes.push({ id: 'investigate', objective: 'Test explanations against live business signals.', inputs: ['specialist findings', 'facts', 'metrics', 'relevant records'], output: 'findings and evidence', risk: 'low', requiresApproval: false, dependsOn: [specialist === 'platform' && skill.slug === 'chrome-product-review' ? 'browser-review' : 'delegate'], verification: 'each material finding has supporting evidence', specialist })
    }
    if (mode === 'execute' || mode === 'support') {
      nodes.push({ id: 'act', objective: 'Execute the smallest permitted action that achieves the requested outcome.', inputs: ['verified specialist findings', 'user permissions', 'business policy', 'skill contract', 'decision signal'], output: 'operation result', risk, requiresApproval: risk === 'high' || risk === 'critical' || skill.approvalRequired || nativeRequiresReview, dependsOn: [specialist === 'platform' && skill.slug === 'chrome-product-review' ? 'browser-review' : 'delegate'], verification: skill.verification, specialist, action: true })
      nodes.push({ id: 'verify', objective: 'Verify the real system state after execution.', inputs: ['operation result', 'system of record'], output: 'verification evidence', risk: 'low', requiresApproval: false, dependsOn: ['act'], verification: 'post-action state matches the requested outcome' })
    }

    const plan = {
      runId: `sarah_${crypto.randomUUID()}`,
      businessId,
      mode,
      objective: question,
      specialist,
      delegation,
      decision: { provider: 'avenize-native', choice: nativeDecision.choice, confidence: nativeDecision.confidence, probabilities: nativeDecision.probabilities, reason: nativeDecision.reason },
      nodes,
      approvalRequired: nodes.some(node => node.requiresApproval),
      policy: 'Avenize-native decision authority; bounded delegation; skills are enforced tool contracts; memory is contextual evidence only; Sarah adjudicates; evidence before completion claims',
      memoryContext: memoryContext(memories ?? []),
      skill,
    }
    return reply({ assistant: 'Sarah', planner: 'avenize-native', plan, memoryCount: (memories ?? []).length, skill })
  } catch (error) {
    console.error('[sarah-plan]', error)
    return reply({ error: 'Unable to create a Sarah plan.' }, 500, cors)
  }
})
