import { assertEquals } from 'https://deno.land/std@0.224.0/assert/mod.ts'
import { executeSarahNode } from './sarah-execution.ts'
import type { SarahPlan } from './sarah-orchestrator.ts'

const plan = (requiresApproval = false): SarahPlan => ({
  runId: 'sarah_test', mode: 'execute', objective: 'create a task to call the customer',
  nodes: [
    { id: 'understand', objective: '', inputs: [], output: '', risk: 'low', requiresApproval: false, dependsOn: [], verification: '' },
    { id: 'check-data', objective: '', inputs: [], output: '', risk: 'low', requiresApproval: false, dependsOn: ['understand'], verification: '' },
    { id: 'act', objective: '', inputs: [], output: '', risk: requiresApproval ? 'high' : 'medium', requiresApproval, dependsOn: ['check-data'], verification: '' },
    { id: 'verify', objective: '', inputs: [], output: '', risk: 'low', requiresApproval: false, dependsOn: ['act'], verification: '' },
  ], approvalRequired: requiresApproval, policy: 'test',
})

Deno.test('Sarah blocks unknown nodes', async () => {
  const result = await executeSarahNode({}, 'b1', 'u1', plan(), 'unknown', { type: 'create_task', title: 'x' })
  assertEquals(result.status, 'blocked')
})

Deno.test('Sarah blocks consequential actions until an approval record exists', async () => {
  const result = await executeSarahNode({}, 'b1', 'u1', plan(true), 'act', { type: 'create_task', title: 'x' }, true)
  assertEquals(result.status, 'blocked')
  assertEquals(result.error, 'Consequential action requires an authorized approval record.')
})

Deno.test('Sarah does not execute when action details are invalid', async () => {
  const result = await executeSarahNode({}, 'b1', 'u1', plan(), 'act', { type: 'create_task', title: '' })
  assertEquals(result.status, 'failed')
})
