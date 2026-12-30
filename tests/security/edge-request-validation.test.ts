import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { parseStrictJsonObject, rejectUnknownFields } from '../../supabase/functions/_shared/strictJsonObject'
import { parseSingleBoundedIntegerQueryParam } from '../../supabase/functions/_shared/strictQueryParams'

const request = (value: unknown, contentType = 'application/json') =>
  new Request('https://avenize.test/edge', {
    method: 'POST',
    headers: { 'Content-Type': contentType },
    body: JSON.stringify(value),
  })

describe('strict edge request validation', () => {
  it('accepts only one bounded decimal integer query value', () => {
    const url = (query = '') => new URL(`https://avenize.test/edge${query}`)
    expect(parseSingleBoundedIntegerQueryParam(url(''), 'limit', 50, 1, 200)).toEqual({ ok: true, value: 50 })
    expect(parseSingleBoundedIntegerQueryParam(url('?limit=1'), 'limit', 50, 1, 200)).toEqual({ ok: true, value: 1 })
    expect(parseSingleBoundedIntegerQueryParam(url('?limit=200'), 'limit', 50, 1, 200)).toEqual({ ok: true, value: 200 })
    for (const query of ['?limit=0', '?limit=-1', '?limit=201', '?limit=1.5', '?limit=1e2', '?limit=NaN', '?limit=%20', '?limit=1&limit=2']) {
      expect(parseSingleBoundedIntegerQueryParam(url(query), 'limit', 50, 1, 200)).toMatchObject({ ok: false })
    }
  })

  it('accepts only bounded JSON objects', async () => {
    const parsed = await parseStrictJsonObject(request({ capture_id: 'valid' }))
    expect(parsed).toEqual({ ok: true, value: { capture_id: 'valid' } })
  })

  it('rejects non-JSON content types, arrays and primitive JSON', async () => {
    expect(await parseStrictJsonObject(request({}, 'text/plain'))).toMatchObject({ ok: false, status: 400 })
    expect(await parseStrictJsonObject(request([]))).toMatchObject({ ok: false, status: 400 })
    expect(await parseStrictJsonObject(request(null))).toMatchObject({ ok: false, status: 400 })
  })

  it('rejects bodies exceeding the configured byte limit', async () => {
    expect(await parseStrictJsonObject(request({ question: 'long' }), 4)).toMatchObject({ ok: false, status: 413 })
  })

  it('rejects fields outside the endpoint-specific allowlist', () => {
    expect(rejectUnknownFields({ reference: 'ref_1', amount: 1 }, ['reference'])).toEqual(['amount'])
  })

  it('keeps payment reconciliation, capture processing and Sarah requests strict', () => {
    const root = process.cwd()
    const paystack = readFileSync(resolve(root, 'supabase/functions/paystack-reconcile/index.ts'), 'utf8')
    const paystackVerify = readFileSync(resolve(root, 'supabase/functions/paystack-verify/index.ts'), 'utf8')
    const capture = readFileSync(resolve(root, 'supabase/functions/capture-process/index.ts'), 'utf8')
    const sarah = readFileSync(resolve(root, 'supabase/functions/ask-avenize/index.ts'), 'utf8')
    const plan = readFileSync(resolve(root, 'supabase/functions/sarah-plan/index.ts'), 'utf8')
    const approval = readFileSync(resolve(root, 'supabase/functions/sarah-approval/index.ts'), 'utf8')
    const adjudicate = readFileSync(resolve(root, 'supabase/functions/sarah-adjudicate/index.ts'), 'utf8')
    const delegate = readFileSync(resolve(root, 'supabase/functions/sarah-delegate/index.ts'), 'utf8')
    const decision = readFileSync(resolve(root, 'supabase/functions/sarah-decision/index.ts'), 'utf8')
    const clientOrchestrator = readFileSync(resolve(root, 'src/lib/sarahOrchestrator.ts'), 'utf8')
    const automation = readFileSync(resolve(root, 'supabase/functions/execute-automation/index.ts'), 'utf8')
    const automationPage = readFileSync(resolve(root, 'src/pages/Automations.tsx'), 'utf8')
    const intentGateway = readFileSync(resolve(root, 'supabase/functions/parse-intent/index.ts'), 'utf8')
    const specialistRun = readFileSync(resolve(root, 'supabase/functions/sarah-specialist-run/index.ts'), 'utf8')
    const emailService = readFileSync(resolve(root, 'supabase/functions/email-service/index.ts'), 'utf8')
    const apiGateway = readFileSync(resolve(root, 'supabase/functions/api-gateway/index.ts'), 'utf8')

    expect(paystack).toContain('parseStrictJsonObject(req)')
    expect(paystack).toContain("rejectUnknownFields(body,['reference','planCode','billingCycle','currency','testReference'])")
    expect(paystack).toContain("Provide either reference or testReference, not both")
    // Browser verification now uses the same atomic, idempotent settlement RPC
    // as the webhook path; the old claim/processing RPC contract no longer exists.
    expect(paystackVerify).toContain("admin.rpc('settle_provider_payment'")
    expect(paystackVerify).toContain('p_event_id: eventId')
    expect(paystackVerify).toContain('if (settlementError)')
    expect(paystackVerify).not.toContain('pendingClaim')
    expect(paystackVerify).not.toContain('processingClaim')
    expect(capture).toContain('parseStrictJsonObject(req)')
    expect(capture).toContain('rejectUnknownFields(body, ["capture_id"])')
    expect(capture).toContain('capture_id is invalid')
    expect(capture).toContain('.eq("active", true)')
    expect(capture).toContain('if (staffError)')
    expect(capture).toContain('if (existingError)')
    expect(capture).toContain('if (captureError)')
    expect(sarah).toContain('parseStrictJsonObject(req)')
    expect(sarah).toContain("rejectUnknownFields(body,['question'])")
    expect(sarah).toContain(".eq('active',true)")
    for (const endpoint of [plan, adjudicate, delegate]) {
      expect(endpoint).toContain('parseStrictJsonObject(req)')
      expect(endpoint).toContain("rejectUnknownFields(body,['question'])")
    }
    expect(plan).toContain(".eq('is_active',true)")
    expect(approval).toContain("const intentFields=['actionType','target','affectedObject','requestedChange','risk','requiresApproval','missingFields','rationale','consequence','affects']")
    expect(approval).toContain("intentRecord.requiresApproval!==true")
    expect(decision).toContain('parseStrictJsonObject(req)')
    expect(decision).toContain("rejectUnknownFields(body, ['question', 'request_kind', 'deterministic_risk'])")
    expect(decision).toContain("'recommendation', 'planning', 'analysis'")
    expect(decision).toContain("'critical', 'severe'")
    expect(clientOrchestrator).toContain("invoke('sarah-plan',{body:{question}})")
    expect(clientOrchestrator).not.toContain('body:{question,permissions}')
    expect(clientOrchestrator).toContain('assignee_id?:string')
    expect(automation).toContain('parseStrictJsonObject(req)')
    expect(automation).toContain("rejectUnknownFields(body, ['trigger','payload','automation_id'])")
    expect(automation).toContain('resolveBusinessMemberUserId')
    expect(automation).toContain("eq('business_id', automation.business_id)")
    expect(automation).toContain('Task assignee is not an active member of this business')
    expect(automation).toContain("eq('business_id', automation.business_id)")
    expect(automation).toContain('Target channel is not in the automation business')
    expect(automation).toContain('Deal not found in the automation business')
    expect(automationPage).toContain('payload: { user_id: staff?.user_id, staff_id: staff?.id }')
    expect(intentGateway).toContain('parseStrictJsonObject(req)')
    expect(intentGateway).toContain("rejectUnknownFields(body, ['text','agent_id'])")
    expect(specialistRun).toContain('parseStrictJsonObject(req)')
    expect(specialistRun).toContain("rejectUnknownFields(body,['question'])")
    expect(emailService).toContain('parseStrictJsonObject(req)')
    expect(emailService).toContain("const allowedFields = action === 'send' ? ['action','emailEventId'] : ['action','limit']")
    expect(emailService).toContain('rejectUnknownFields(body, allowedFields)')
    expect(emailService).toContain('emailEventId is invalid')
    expect(apiGateway).toContain('parseSingleBoundedIntegerQueryParam(url, \'limit\', 50, 1, 200)')
    expect(apiGateway).toContain('unsupportedQueryParams')
    expect(apiGateway).not.toContain('parseInt(url.searchParams.get(\'limit\')')
    expect(apiGateway).not.toContain('detail: error.message')
  })
  it('validates Sarah state-changing actions with action-specific allowlists', async () => {
    const { parseSarahExecutionAction } = await import('../../supabase/functions/_shared/sarah-execution')
    expect(parseSarahExecutionAction({ type: 'create_task', title: 'Follow up' })).toMatchObject({ ok: true })
    expect(parseSarahExecutionAction({ type: 'create_task', title: 'Follow up', description: '', assignee_id: null })).toMatchObject({ ok: true, action: { type: 'create_task', title: 'Follow up' } })
    expect(parseSarahExecutionAction({ type: 'create_task', title: 'Follow up', assigned_to: '11111111-1111-4111-8111-111111111111' })).toMatchObject({ ok: true, action: { assignee_id: '11111111-1111-4111-8111-111111111111' } })
    expect(parseSarahExecutionAction({ type: 'create_task', title: 'Follow up', assignee_id: '11111111-1111-4111-8111-111111111111' })).toMatchObject({ ok: true, action: { assignee_id: '11111111-1111-4111-8111-111111111111' } })
    expect(parseSarahExecutionAction({ type: 'create_task', title: 'Follow up', business_id: 'other-tenant' })).toMatchObject({ ok: false })
    expect(parseSarahExecutionAction({ type: 'send_notification', user_id: 'not-a-uuid', title: 'Hi', message: 'Hello' })).toMatchObject({ ok: false })
    expect(parseSarahExecutionAction({ type: 'update_deal', deal_id: '11111111-1111-4111-8111-111111111111', amount: 100 })).toMatchObject({ ok: false })
  })

})
