import { resolveSarahSkill, routeSarahSkill } from './sarah-skill-routing.ts'

Deno.test('built-in Sarah skills use least-privilege tool allowlists', () => {
  const briefing = routeSarahSkill('business-intelligence', 'Summarize the business')
  const operations = routeSarahSkill('operations', 'Create a task for the team')
  const pipeline = routeSarahSkill('sales', 'Update a deal stage')
  const support = routeSarahSkill('customer-service', 'Send an internal support follow-up')

  if (briefing.allowedTools.length !== 0) throw new Error('read-only briefing must have no action tools')
  if (!operations.allowedTools.includes('create_task') || !operations.allowedTools.includes('send_notification')) throw new Error('operations skill must expose only its declared tools')
  if (pipeline.allowedTools.length !== 1 || pipeline.allowedTools[0] !== 'update_deal') throw new Error('pipeline skill must expose deal updates only')
  if (!support.allowedTools.includes('send_notification')) throw new Error('support skill must expose internal follow-up')
})

Deno.test('custom Sarah skill allowlists discard unknown tool names', async () => {
  const row = {
    slug: 'operations-review',
    name: 'Custom operations',
    objective: 'Coordinate operational work',
    risk_class: 'medium',
    approval_required: true,
    verification_rule: 'Verify the resulting task record.',
    allowed_tools: ['create_task', 'send_notification', 'delete_business', 'run_sql'],
  }
  const builder: any = {
    select() { return this },
    eq() { return this },
    order() { return this },
    limit() { return this },
    maybeSingle() { return Promise.resolve({ data: row, error: null }) },
  }
  const client: any = { from: () => builder }
  const skill = await resolveSarahSkill(client, '550e8400-e29b-41d4-a716-446655440000', 'operations', 'Create an operations task')

  if (skill.allowedTools.length !== 2) throw new Error('unknown tools must be removed from custom skill allowlists')
  if (skill.allowedTools.some(tool => !['create_task', 'send_notification'].includes(tool))) throw new Error('only implemented Sarah tools may be authorized')
  if (!skill.approvalRequired || skill.risk !== 'medium') throw new Error('custom skill risk and approval policy must be preserved')
})
