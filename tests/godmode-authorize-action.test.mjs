import test from 'node:test'
import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'

const script = new URL('../scripts/godmode-authorize-action.mjs', import.meta.url)
const run = (...args) => spawnSync(process.execPath, [script.pathname, ...args], { encoding: 'utf8' })

test('CLI allows a bounded feature branch request', () => {
  const result = run('--action', 'edit_feature_branch', '--environment', 'local', '--branch', 'feat/example', '--parallel-workstreams', '1')
  assert.equal(result.status, 0)
  assert.equal(JSON.parse(result.stdout).status, 'ALLOWED')
})

test('CLI denies production actions', () => {
  const result = run('--action', 'deploy_production', '--environment', 'local', '--branch', 'feat/example', '--parallel-workstreams', '1')
  assert.equal(result.status, 4)
  assert.equal(JSON.parse(result.stdout).status, 'DENIED')
})

test('CLI stops for actions that need separate approval', () => {
  const result = run('--action', 'request_production_deploy', '--environment', 'local', '--branch', 'feat/example', '--parallel-workstreams', '1')
  assert.equal(result.status, 3)
  assert.equal(JSON.parse(result.stdout).status, 'APPROVAL REQUIRED')
})

test('CLI rejects malformed arguments', () => {
  const result = run('--action', 'edit_feature_branch', '--environment', 'local', '--parallel-workstreams', 'many')
  assert.equal(result.status, 2)
})
