import { assertEquals, assert } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { createSarahPlan, hasBlockingFailure, isPlanComplete, nextRunnableNodes } from './sarah-orchestrator.ts'

Deno.test('Sarah creates a bounded investigation graph', () => {
  const plan = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'Why did revenue fall this month?',
    hasLiveData: true,
  })

  assertEquals(plan.mode, 'investigate')
  assertEquals(plan.approvalRequired, false)
  // understand -> check-data -> delegate are the shared spine; investigate is
  // appended for investigation mode, so the graph is bounded to 4 nodes.
  assert(plan.nodes.length <= 4)
  assertEquals(plan.nodes[0].id, 'understand')
  assertEquals(plan.nodes[1].id, 'check-data')
  assertEquals(plan.nodes[2].id, 'delegate')
  assertEquals(plan.nodes[3].id, 'investigate')
})

Deno.test('Sarah marks consequential actions for approval', () => {
  const plan = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'Refund this customer',
    hasLiveData: true,
  })

  assertEquals(plan.mode, 'execute')
  assertEquals(plan.approvalRequired, true)
  assert(plan.nodes.some(node => node.id === 'act' && node.requiresApproval))
})

Deno.test('Sarah requires approval for externally visible and irreversible requests', () => {
  const external = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'Send this update to the customer',
    hasLiveData: true,
  })
  const irreversible = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'Delete this record permanently',
    hasLiveData: true,
  })
  assertEquals(external.approvalRequired, true)
  assertEquals(external.nodes.find(node => node.id === 'act')?.risk, 'high')
  assertEquals(irreversible.nodes.find(node => node.id === 'act')?.risk, 'critical')
})

Deno.test('Sarah only exposes nodes whose dependencies are verified', () => {
  const plan = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'What should I focus on?',
    hasLiveData: true,
  })

  assertEquals(nextRunnableNodes(plan, {}).map(node => node.id), ['understand'])
  assertEquals(nextRunnableNodes(plan, { understand: 'verified' }).map(node => node.id), ['check-data'])
})

Deno.test('Sarah completion and failure states are explicit', () => {
  const plan = createSarahPlan({
    businessId: 'b1',
    userId: 'u1',
    question: 'Create a task for the sales team',
    hasLiveData: true,
  })

  assertEquals(isPlanComplete(plan, { understand: 'verified', 'check-data': 'verified', delegate: 'verified', act: 'verified', verify: 'verified' }), true)
  assertEquals(hasBlockingFailure(plan, { understand: 'verified', 'check-data': 'verified', delegate: 'verified', act: 'failed', verify: 'pending' }), true)
})
