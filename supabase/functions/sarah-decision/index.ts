import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { evaluateNativeDecision } from './native.ts'
import { resolveBusinessMembership } from '../_shared/security.ts'

const ALLOWED_ORIGINS = new Set(['https://avenize.com','https://www.avenize.com','https://app.avenize.com'])
const corsHeaders = (origin?: string | null) => ({
  'Access-Control-Allow-Origin': origin && ALLOWED_ORIGINS.has(origin) ? origin : 'https://app.avenize.com',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Vary': 'Origin',
})
const reply = (body: unknown, status = 200, headers: Record<string, string> = corsHeaders()) =>
  new Response(JSON.stringify(body), { status, headers: { ...headers, 'Content-Type': 'application/json' } })

async function sha256(value: string): Promise<string> {
  const bytes = new TextEncoder().encode(value)
  const digest = await crypto.subtle.digest('SHA-256', bytes)
  return Array.from(new Uint8Array(digest)).map(byte => byte.toString(16).padStart(2, '0')).join('')
}

Deno.serve(async req => {
  const cors = corsHeaders(req.headers.get('Origin'))
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply({ error: 'Method not allowed' }, 405, cors)

  const url = Deno.env.get('SUPABASE_URL')
  const anon = Deno.env.get('SUPABASE_ANON_KEY')
  if (!url || !anon) return reply({ error: 'Supabase runtime is not configured.' }, 500, cors)

  const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!jwt) return reply({ error: 'Unauthorized' }, 401, cors)

  const client = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${jwt}` } } })

  try {
    const { data: userData } = await client.auth.getUser()
    const user = userData?.user
    if (!user) return reply({ error: 'Unauthorized' }, 401, cors)

    const body = await req.json().catch(() => null)
    const requestedBusinessId = String(body?.business_id || body?.businessId || '').trim() || undefined
    const staff = await resolveBusinessMembership(client, user.id, requestedBusinessId)
    if (!staff?.business_id) {
      return reply({ error: 'An unambiguous active business membership is required. Supply business_id for multi-business users.' }, 403, cors)
    }

    const question = String(body?.question || '').trim()
    if (!question || question.length > 2000) return reply({ error: 'A question between 1 and 2000 characters is required.' }, 400, cors)

    const requestKind = String(body?.request_kind || 'general')
    const deterministicRisk = String(body?.deterministic_risk || 'low')
    const decision = evaluateNativeDecision({
      question,
      request_kind: requestKind,
      deterministic_risk: deterministicRisk,
    })

    const { error: auditError } = await client.from('decision_audit_log').insert({
      business_id: staff.business_id,
      actor_user_id: user.id,
      source: decision.source,
      policy_version: decision.policy_version,
      request_kind: requestKind,
      question_hash: await sha256(question),
      decision: decision.decision,
      confidence: decision.confidence,
      requires_human: decision.requires_human,
      reason: decision.reason,
      evidence: decision.evidence,
    })

    if (auditError) {
      console.error('[sarah-decision:audit]', auditError)
    }

    return reply({
      decision,
      policy: 'Avenize native decision engine is authoritative pre-ads. External decision providers are optional adapters and are not required for operation.',
      audit_recorded: !auditError,
    }, 200, cors)
  } catch (error) {
    console.error('[sarah-decision]', error)
    return reply({ error: 'Unable to evaluate the decision.' }, 500, cors)
  }
})