import test from 'node:test'
import assert from 'node:assert/strict'
import { classifyRunnerAllocation, domainFromLabels, summarizeChecks } from '../scripts/godmode-portfolio-lib.mjs'

test('empty checks remain NOT VERIFIED', () => {
  assert.equal(summarizeChecks([]).status, 'NOT VERIFIED')
})

test('all successful checks produce PASS', () => {
  const result = summarizeChecks([
    { name: 'typecheck', status: 'completed', conclusion: 'success' },
    { name: 'lint', status: 'completed', conclusion: 'success' },
    { name: 'policy', status: 'completed', conclusion: 'neutral' },
  ])
  assert.equal(result.status, 'PASS')
  assert.equal(result.total, 3)
})

test('a failed check produces FAIL', () => {
  const result = summarizeChecks([
    { name: 'unit', status: 'completed', conclusion: 'success' },
    { name: 'security', status: 'completed', conclusion: 'failure' },
  ])
  assert.equal(result.status, 'FAIL')
  assert.equal(result.failed, 1)
})

test('queued or running checks produce BLOCKED', () => {
  const result = summarizeChecks([
    { name: 'unit', status: 'completed', conclusion: 'success' },
    { name: 'integration', status: 'queued', conclusion: null },
  ])
  assert.equal(result.status, 'BLOCKED')
  assert.equal(result.pending, 1)
})

test('skipped checks never produce PASS', () => {
  const result = summarizeChecks([
    { name: 'unit', status: 'completed', conclusion: 'success' },
    { name: 'browser', status: 'completed', conclusion: 'skipped' },
  ])
  assert.equal(result.status, 'NOT VERIFIED')
  assert.equal(result.unverified, 1)
})

test('unknown completed conclusions remain NOT VERIFIED', () => {
  assert.equal(summarizeChecks([
    { name: 'agent', status: 'completed', conclusion: null },
  ]).status, 'NOT VERIFIED')
})

test('domain classification uses only approved exact labels', () => {
  assert.deepEqual(
    domainFromLabels([{ name: 'security' }, { name: 'customer-experience' }, { name: 'urgent' }]),
    ['customer-experience', 'security'],
  )
})

test('malformed check and label inputs fail closed', () => {
  assert.throws(() => summarizeChecks(null), TypeError)
  assert.throws(() => domainFromLabels('security'), TypeError)
})

test('truncated check lists never produce PASS', () => {
  const result = summarizeChecks([
    { name: 'typecheck', status: 'completed', conclusion: 'success' },
  ], { truncated: true })
  assert.equal(result.status, 'NOT VERIFIED')
  assert.equal(result.truncated, true)
})

test('runner allocation failure is BLOCKED when no job starts', () => {
  assert.equal(classifyRunnerAllocation([
    { conclusion: 'failure', runner_id: 0, steps: [] },
    { conclusion: 'failure', runner_id: 0, steps: [] },
    { conclusion: 'skipped', runner_id: null, steps: [] },
  ]), 'BLOCKED')
})

test('a job that ran and failed is not classified as runner blocked', () => {
  assert.equal(classifyRunnerAllocation([
    { conclusion: 'failure', runner_id: 42, steps: [{ name: 'test', conclusion: 'failure' }] },
  ]), 'NOT RUNNER BLOCKED')
})

test('missing job evidence remains NOT VERIFIED', () => {
  assert.equal(classifyRunnerAllocation([]), 'NOT VERIFIED')
  assert.throws(() => classifyRunnerAllocation(null), TypeError)
})
