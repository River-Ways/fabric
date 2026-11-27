#!/usr/bin/env node
import { readFile } from 'node:fs/promises'
import { evaluateGodmodeAction } from './godmode-autonomy-policy.mjs'

const usage = 'node scripts/godmode-authorize-action.mjs --action ACTION --environment local|isolated_ci --branch feat/name --parallel-workstreams 1'
const values = new Map()
const flags = new Set(['--writes-production', '--customer-data-access', '--customer-communication', '--live-security-test', '--paid-runner'])
for (let index = 2; index < process.argv.length; index += 1) {
  const key = process.argv[index]
  if (key === '--help') {
    process.stdout.write(`${usage}\n`)
    process.exit(0)
  }
  if (!key.startsWith('--') || values.has(key)) {
    process.stderr.write(`Invalid or duplicate argument: ${key}\n${usage}\n`)
    process.exit(2)
  }
  if (flags.has(key)) {
    values.set(key, true)
    continue
  }
  const value = process.argv[index + 1]
  if (!value || value.startsWith('--')) {
    process.stderr.write(`Missing value for ${key}\n${usage}\n`)
    process.exit(2)
  }
  values.set(key, value)
  index += 1
}
const allowedKeys = new Set(['--action', '--environment', '--branch', '--parallel-workstreams', ...flags])
for (const key of values.keys()) if (!allowedKeys.has(key)) {
  process.stderr.write(`Unknown argument: ${key}\n${usage}\n`)
  process.exit(2)
}
const parallel = Number(values.get('--parallel-workstreams'))
if (!Number.isInteger(parallel)) {
  process.stderr.write(`A valid --parallel-workstreams value is required\n${usage}\n`)
  process.exit(2)
}
const request = {
  action: values.get('--action'),
  target_environment: values.get('--environment'),
  target_branch: values.get('--branch'),
  parallel_workstreams: parallel,
  writes_production: values.has('--writes-production'),
  customer_data_access: values.has('--customer-data-access'),
  customer_communication: values.has('--customer-communication'),
  live_security_test: values.has('--live-security-test'),
  paid_runner: values.has('--paid-runner'),
}
try {
  const policy = JSON.parse(await readFile(new URL('../policy/godmode-autonomy-policy.json', import.meta.url), 'utf8'))
  const result = evaluateGodmodeAction(policy, request)
  process.stdout.write(`${JSON.stringify(result)}\n`)
  process.exit(result.status === 'ALLOWED' ? 0 : result.status === 'APPROVAL REQUIRED' ? 3 : 4)
} catch (error) {
  process.stderr.write(`Policy evaluation failed: ${error instanceof Error ? error.message : 'unknown error'}\n`)
  process.exit(5)
}
