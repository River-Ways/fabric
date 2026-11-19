import test from 'node:test'
import assert from 'node:assert/strict'
import { commandForGodmodeTask, validateGodmodeCheckoutBranch, validateGodmodeTask } from '../scripts/godmode-task-runner-lib.mjs'

const task = (overrides = {}) => ({
  action: 'run_local_tests',
  target_environment: 'local',
  target_branch: 'feat/godmode-next',
  parallel_workstreams: 1,
  check_suite: 'godmode_contracts',
  ...overrides,
})

test('accepts a policy-scoped Godmode contract test task', () => {
  assert.deepEqual(validateGodmodeTask(task()), { valid: true, errors: [] })
})

test('returns only the fixed Node test command', () => {
  const command = commandForGodmodeTask(task())
  assert.equal(command.args[0], '--test')
  assert.equal(command.args.includes('tests/godmode-portfolio.test.mjs'), true)
  assert.equal(command.args.some((arg) => arg.includes(';') || arg.includes('&&')), false)
})

test('rejects arbitrary commands and unknown check suites', () => {
  assert.equal(validateGodmodeTask(task({ command: 'rm -rf /' })).valid, false)
  assert.equal(validateGodmodeTask(task({ check_suite: 'shell' })).valid, false)
})

test('rejects production environments and protected branches', () => {
  assert.equal(validateGodmodeTask(task({ target_environment: 'production' })).valid, false)
  assert.equal(validateGodmodeTask(task({ target_branch: 'main' })).valid, false)
})

test('rejects customer-data tasks and extra request fields', () => {
  assert.equal(validateGodmodeTask(task({ customer_data: true })).valid, false)
  assert.equal(validateGodmodeTask(null).valid, false)
})

test('enforces the four-workstream limit', () => {
  assert.equal(validateGodmodeTask(task({ parallel_workstreams: 4 })).valid, true)
  assert.equal(validateGodmodeTask(task({ parallel_workstreams: 5 })).valid, false)
  assert.throws(() => commandForGodmodeTask(task({ check_suite: 'unknown' })), TypeError)
})

test('requires the real checkout branch to match the task branch', () => {
  assert.deepEqual(validateGodmodeCheckoutBranch(task(), 'feat/godmode-next'), { valid: true, errors: [] })
  assert.equal(validateGodmodeCheckoutBranch(task(), 'main').valid, false)
  assert.equal(validateGodmodeCheckoutBranch(task(), '').valid, false)
})
