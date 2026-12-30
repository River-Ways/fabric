import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { parseStrictJsonObject, rejectUnknownFields } from '../../supabase/functions/_shared/strictJsonObject'

const request = (value: unknown, contentType = 'application/json') =>
  new Request('https://avenize.test/edge', {
    method: 'POST',
    headers: { 'Content-Type': contentType },
    body: JSON.stringify(value),
  })

describe('strict edge request validation', () => {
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

    expect(paystack).toContain('parseStrictJsonObject(req)')
    expect(paystack).toContain("rejectUnknownFields(body,['reference','planCode','billingCycle','currency','testReference'])")
    expect(paystack).toContain("Provide either reference or testReference, not both")
    expect(paystackVerify).toContain("if (pendingClaim.error) return json({ error: 'Could not claim payment settlement' }, 500, origin)")
    expect(paystackVerify).toContain("if (processingClaim.error) return json({ error: 'Could not claim payment settlement' }, 500, origin)")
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
  })
  it('keeps export, invitation, campaign and billing entrypoints tenant-scoped and allowlisted', () => {
    const root = process.cwd()
    const exportData = readFileSync(resolve(root, 'supabase/functions/export-business-data/index.ts'), 'utf8')
    const invitation = readFileSync(resolve(root, 'supabase/functions/portal-invitation-send/index.ts'), 'utf8')
    const campaign = readFileSync(resolve(root, 'supabase/functions/campaign-send/index.ts'), 'utf8')
    const paddle = readFileSync(resolve(root, 'supabase/functions/paddle-checkout/index.ts'), 'utf8')
    const subscription = readFileSync(resolve(root, 'supabase/functions/subscription-management/index.ts'), 'utf8')
    const transcribe = readFileSync(resolve(root, 'supabase/functions/transcribe-meeting/index.ts'), 'utf8')
    const askAvenize = readFileSync(resolve(root, 'supabase/functions/ask-avenize/index.ts'), 'utf8')
    const sarahPlan = readFileSync(resolve(root, 'supabase/functions/sarah-plan/index.ts'), 'utf8')
    const sarahDelegate = readFileSync(resolve(root, 'supabase/functions/sarah-delegate/index.ts'), 'utf8')
    const sarahApproval = readFileSync(resolve(root, 'supabase/functions/sarah-approval/index.ts'), 'utf8')
    const sarahAdjudicate = readFileSync(resolve(root, 'supabase/functions/sarah-adjudicate/index.ts'), 'utf8')
    const sarahDecision = readFileSync(resolve(root, 'supabase/functions/sarah-decision/index.ts'), 'utf8')
    const sarahSpecialist = readFileSync(resolve(root, 'supabase/functions/sarah-specialist-run/index.ts'), 'utf8')
    const sarahExecute = readFileSync(resolve(root, 'supabase/functions/sarah-execute/index.ts'), 'utf8')
    const executeAutomation = readFileSync(resolve(root, 'supabase/functions/execute-automation/index.ts'), 'utf8')
    const maxkb = readFileSync(resolve(root, 'supabase/functions/maxkb-knowledge/index.ts'), 'utf8')

    expect(exportData).toContain('parseStrictJsonObject(req, 16_384)')
    expect(exportData).toContain('rejectUnknownFields(body, ["businessId", "entityType", "format"])')
    expect(exportData).toContain('memberBusinessIds.includes(businessId)')
    expect(exportData).toContain("rpc(\"can_export_business_data\"")

    expect(invitation).toContain('parseStrictJsonObject(req)')
    expect(invitation).toContain("rejectUnknownFields(body,['invitation_id'])")
    expect(invitation).toContain(".eq('business_id',inv.business_id).eq('user_id',user.id).eq('active',true)")

    expect(campaign).toContain('parseStrictJsonObject(req)')
    expect(campaign).toContain("rejectUnknownFields(body, ['campaignId'])")
    expect(campaign).toContain(".eq('id', campaignId)")
    expect(campaign).toContain(".in('business_id', authorizedBusinessIds)")
    expect(campaign).toContain("row.active === true && row.is_active !== false")
    expect(campaign).toContain("authorizedStaffRows.find((row) => row.business_id === campaign.business_id)")
    expect(campaign).toContain("['owner', 'admin', 'manager'].includes(staff.role)")
    expect(campaign).toContain(".eq('id', campaign.id)")
    expect(campaign).toContain(".eq('business_id', staff.business_id)")
    expect(campaign).toContain(".eq('business_id', staff.business_id).eq('status', 'active')")

    expect(paddle).toContain('parseStrictJsonObject(req)')
    expect(paddle).toContain("rejectUnknownFields(body, ['nativeApp', 'planCode', 'billingCycle', 'attribution'])")
    expect(paddle).toContain("['owner', 'admin'].includes(row.role)")
    expect(paddle).toContain("memberBusinessIds.length !== 1")
    expect(paddle).not.toContain(".limit(1)")
    expect(paddle).toContain(".from('pricing_tiers')")
    expect(paddle).toContain('catalogCents')

    expect(subscription).toContain('parseStrictJsonObject(req)')
    expect(subscription).toContain("allowedFields:Record<string,readonly string[]>")
    expect(subscription).toContain("['owner','admin'].includes(row.role)")
    expect(subscription).toContain("memberBusinessIds.length!==1")
    const subscriptionMembershipStart = subscription.indexOf("admin.from('staff')")
    const subscriptionMembershipEnd = subscription.indexOf("const activeStaffRows", subscriptionMembershipStart)
    expect(subscriptionMembershipStart).toBeGreaterThanOrEqual(0)
    expect(subscriptionMembershipEnd).toBeGreaterThan(subscriptionMembershipStart)
    const subscriptionMembership = subscription.slice(subscriptionMembershipStart, subscriptionMembershipEnd)
    expect(subscriptionMembership).not.toContain(".limit(1)")
    expect(subscription).toContain("plan_price_cents")

    expect(transcribe).toContain(".eq('id',meetingId).maybeSingle()")
    expect(transcribe).toContain(".eq('business_id',meeting.business_id)")
    expect(transcribe).toContain(".in('staff_id',staffIds)")
    expect(transcribe).not.toContain(".limit(1)")

    expect(askAvenize).toContain("memberBusinessIds.length!==1")
    expect(askAvenize).toContain("Select a business before asking Sarah")
    expect(askAvenize).not.toContain(".limit(1)")
    expect(sarahPlan).toContain("memberBusinessIds.length!==1")
    expect(sarahPlan).toContain("Select a business before asking Sarah to plan")
    expect(sarahPlan).not.toContain(".limit(1)")
    for (const endpoint of [sarahDelegate, sarahApproval, sarahAdjudicate]) {
      expect(endpoint).toContain("memberBusinessIds.length")
      expect(endpoint).toContain("Multiple active business memberships found")
      expect(endpoint).not.toContain(".limit(1)")
    }
    for (const endpoint of [sarahDecision, sarahSpecialist, sarahExecute]) {
      expect(endpoint).toContain("Multiple active business memberships found")
      expect(endpoint).not.toContain(".limit(1)")
    }
    expect(executeAutomation).toContain("memberBusinessIds.length !== 1")
    expect(executeAutomation).toContain("Multiple active business memberships found")
    expect(maxkb).toContain("memberBusinessIds.length !== 1")
    expect(maxkb).toContain("Multiple active business memberships found")
    expect(maxkb).not.toContain(".limit(1)")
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
