import { deriveSarahActionPolicy } from './sarah-policy.ts'

Deno.test('low-risk task creation stays inside the normal action path', () => {
  const result = deriveSarahActionPolicy({
    question: 'Create a task for the weekly operations review',
    actionType: 'create_task',
    nodeRisk: 'low',
    skillRisk: 'low',
    skillApprovalRequired: false,
    specialist: 'operations',
  })
  if (result.blocked || result.requiresApproval || result.risk !== 'low') throw new Error('low-risk task should not require approval')
})

Deno.test('deal mutations always require approval even if client intent says otherwise', () => {
  const result = deriveSarahActionPolicy({
    question: 'Update this deal to proposal',
    actionType: 'update_deal',
    nodeRisk: 'low',
    skillRisk: 'low',
    skillApprovalRequired: false,
    specialist: 'sales',
  })
  if (result.blocked || !result.requiresApproval || result.risk !== 'low') throw new Error('deal mutation must require approval')
})

Deno.test('high risk and configured skill approval are enforced server-side', () => {
  const highRisk = deriveSarahActionPolicy({
    question: 'Create a task to close the account',
    actionType: 'create_task',
    nodeRisk: 'high',
    skillRisk: 'low',
    skillApprovalRequired: false,
    specialist: 'operations',
  })
  const skillApproval = deriveSarahActionPolicy({
    question: 'Create a routine task',
    actionType: 'create_task',
    nodeRisk: 'low',
    skillRisk: 'medium',
    skillApprovalRequired: true,
    specialist: 'operations',
  })
  if (!highRisk.requiresApproval || !skillApproval.requiresApproval) throw new Error('risk and skill approval must be enforced')
})

Deno.test('critical skill risk blocks execution rather than allowing approval to override it', () => {
  const result = deriveSarahActionPolicy({
    question: 'Create a task',
    actionType: 'create_task',
    nodeRisk: 'low',
    skillRisk: 'critical',
    skillApprovalRequired: true,
    specialist: 'operations',
  })
  if (!result.blocked || result.requiresApproval) throw new Error('critical risk must be blocked')
})
