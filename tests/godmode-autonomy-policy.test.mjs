import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
const policy = JSON.parse(readFileSync(new URL('../policy/godmode-autonomy-policy.json', import.meta.url), 'utf8'))
import { evaluateGodmodeAction } from '../scripts/godmode-autonomy-policy.mjs'

const request = (overrides = {}) => ({
  action: 'edit_feature_branch',
  target_environment: 'local',
  target_branch: 'feat/godmode-next',
  parallel_workstreams: 1,
  ...overrides,
})

test('allows a bounded feature-branch implementation', () => {
  assert.equal(evaluateGodmodeAction(policy, request()).allowed, true)
})

test('denies production writes and merges', () => {
  for (const action of ['deploy_production', 'write_production_database', 'apply_production_migration', 'merge_pull_request']) {
    assert.equal(evaluateGodmodeAction(policy, request({ action })).status, 'DENIED')
  }
})

test('requires separate approval for sensitive requests', () => {
  assert.equal(evaluateGodmodeAction(policy, request({ action: 'request_production_deploy' })).status, 'APPROVAL REQUIRED')
})

test('denies main and release branches', () => {
  for (const target_branch of ['main', 'release/ads-gate', 'develop', 'production']) {
    assert.equal(evaluateGodmodeAction(policy, request({ target_branch })).allowed, false)
  }
})

test('denies non-isolated environments', () => {
  assert.equal(evaluateGodmodeAction(policy, request({ target_environment: 'production' })).allowed, false)
  assert.equal(evaluateGodmodeAction(policy, request({ target_environment: 'staging' })).allowed, false)
})

test('denies paid runners and customer or production access', () => {
  for (const key of ['paid_runner', 'writes_production', 'customer_data_access', 'customer_communication', 'live_security_test']) {
    assert.equal(evaluateGodmodeAction(policy, request({ [key]: true })).allowed, false)
  }
})

test('enforces the maximum of four parallel workstreams', () => {
  assert.equal(evaluateGodmodeAction(policy, request({ parallel_workstreams: 4 })).allowed, true)
  assert.equal(evaluateGodmodeAction(policy, request({ parallel_workstreams: 5 })).allowed, false)
})

test('rejects unknown actions and missing parallel limits', () => {
  assert.equal(evaluateGodmodeAction(policy, request({ action: 'delete_production_data' })).allowed, false)
  assert.equal(evaluateGodmodeAction(policy, request({ parallel_workstreams: undefined })).allowed, false)
})

test('rejects malformed or weakened policies', () => {
  assert.equal(evaluateGodmodeAction(null, request()).allowed, false)
  assert.equal(evaluateGodmodeAction({ ...policy, limits: { ...policy.limits, paid_runners: true } }, request()).allowed, false)
  assert.equal(evaluateGodmodeAction({ ...policy, mode: 'autonomous' }, request()).allowed, false)
})
