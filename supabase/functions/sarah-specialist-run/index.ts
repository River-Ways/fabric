import { parseStrictJsonObject, rejectUnknownFields } from '../_shared/strictJsonObject.ts'
import { createClient } from 'npm:@supabase/supabase-js@2.112.3'
import { getCorsHeaders } from '../_shared/security.ts'
import { createSarahPlan } from '../_shared/sarah-orchestrator.ts'
import { routeSarahSpecialist } from '../_shared/sarah-specialists.ts'
import { resolveSarahSkill } from '../_shared/sarah-skill-routing.ts'
import { runSarahSpecialist } from '../_shared/sarah-specialist-runtime.ts'
import type { SarahSpecialist } from '../_shared/sarah-specialists.ts'

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const specialists = new Set<SarahSpecialist>(['business-intelligence', 'finance', 'sales', 'crm', 'hr', 'operations', 'marketing', 'meetings', 'customer-service', 'platform'])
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
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)
  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\\s+/i, '')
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
    if (!question || question.length > 2000) return reply({ error: 'Question is required and must be 2,000 characters or fewer.' }, 400, cors)

    const { data: staff, error: staffError } = await client.from('staff').select('id,business_id')
      .eq('user_id', authData.user.id).eq('business_id', businessId).eq('is_active', true).maybeSingle()
    if (staffError || !staff?.id) return reply({ error: 'You do not have an active membership in the selected business.' }, 403, cors)

    const specialist = routeSarahSpecialist(question)
    if (!specialists.has(specialist)) return reply({ error: 'No bounded specialist delegation was required.' }, 400, cors)
    const skill = await resolveSarahSkill(client, businessId, specialist, question)
    const plan = createSarahPlan({
      businessId, userId: authData.user.id, question, permissions: [],
      hasLiveData: true, dataSignals: ['authenticated membership in the selected business'], skill,
    })
    const node = plan.nodes.find(item => item.id === 'delegate')
    if (!node || node.specialist !== specialist || node.dependsOn.includes('act')) {
      return reply({ error: 'Invalid specialist delegation boundary.' }, 403, cors)
    }

    const result = await runSarahSpecialist(client, specialist, {
      businessId,
      objective: plan.delegation?.objective || question,
    })
    return reply({
      assistant: 'Sarah', planner: 'avenize-native', businessId, question,
      specialist, delegation: plan.delegation, nodeId: node.id,
      verification: node.verification, skill, result,
    }, 200, cors)
  } catch (error) {
    console.error('[sarah-specialist-run]', error)
    return reply({ error: 'Unable to run Sarah specialist.' }, 500, cors)
  }
})
