import { executeSarahNode, validateSarahActionPayload, type SarahExecutionAction } from './sarah-execution.ts'
import type { SarahPlan } from './sarah-orchestrator.ts'

const userId = '550e8400-e29b-41d4-a716-446655440000'
const plan = (requiresApproval = false, action = true) => ({
  runId: 'sarah_test',
  businessId: userId,
  mode: 'execute',
  objective: 'Create a task',
  specialist: 'operations',
  delegation: {} as any,
  nodes: [{ id: 'act', objective: 'Create a task', inputs: [], output: 'task', risk: 'low', requiresApproval, dependsOn: [], verification: 'task exists', action }],
  approvalRequired: requiresApproval,
  policy: 'test',
  memoryContext: [],
}) as unknown as SarahPlan

Deno.test('Sarah execution requires the selected skill allowlist before database access', async () => {
  const result = await executeSarahNode({} as any, userId, userId, plan(), 'act', { type: 'create_task', title: 'Prepare weekly review' }, false, [])
  if (result.status !== 'blocked' || result.error !== 'tool_not_allowed') throw new Error('unlisted tool must be blocked before database access')
})

Deno.test('Sarah execution requires approval for approval-gated plan nodes', async () => {
  const result = await executeSarahNode({} as any, userId, userId, plan(true), 'act', { type: 'create_task', title: 'Prepare weekly review' }, false, ['create_task'])
  if (result.status !== 'blocked' || result.error !== 'approval_required') throw new Error('unapproved action must be blocked')
})

Deno.test('Sarah execution refuses non-action plan nodes', async () => {
  const result = await executeSarahNode({} as any, userId, userId, plan(false, false), 'act', { type: 'create_task', title: 'Prepare weekly review' }, false, ['create_task'])
  if (result.status !== 'failed' || result.error !== 'not_executable') throw new Error('analysis-only node must not execute')
})

Deno.test('Sarah action payload validation rejects invalid task dates, priorities and assignees', () => {
  const invalid: SarahExecutionAction = { type: 'create_task', title: 'Task', assigned_to: 'not-a-uuid', due_date: '2025-02-30', priority: 'urgent' }
  const result = validateSarahActionPayload(invalid)
  if (!result) throw new Error('invalid assignee/date must be rejected')
})

Deno.test('Sarah action payload validation accepts valid task and deal contracts', () => {
  const task = validateSarahActionPayload({ type: 'create_task', title: 'Prepare weekly review', assigned_to: userId, due_date: '2025-02-28', priority: 'high' })
  const deal = validateSarahActionPayload({ type: 'update_deal', deal_id: userId, stage: 'hot', notes: 'Follow up next week' })
  if (task || deal) throw new Error('valid task and deal payloads should pass')
})

Deno.test('Sarah notifications require a valid recipient and bounded content', () => {
  const invalid = validateSarahActionPayload({ type: 'send_notification', user_id: 'not-a-uuid', title: '', message: 'hello' })
  const valid = validateSarahActionPayload({ type: 'send_notification', user_id: userId, title: 'Reminder', message: 'Please review the task.' })
  if (!invalid || valid) throw new Error('notification validation failed')
})
