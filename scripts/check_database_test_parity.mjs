#!/usr/bin/env node
/**
 * Keep the GitHub Actions database suite identical to the zero-cost local
 * verifier. A regression test that is not in both paths is not a release gate.
 */
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const root = process.cwd()
const localPath = join(root, 'scripts/verify-local-ci.sh')
const workflowPath = join(root, '.github/workflows/ci.yml')
const local = readFileSync(localPath, 'utf8')
const workflow = readFileSync(workflowPath, 'utf8')

const localMatch = local.match(/^\s*db_specs=\(\s*([\s\S]*?)^\s*\)/m)
if (!localMatch) {
  console.error('[db-test-parity] FAIL: db_specs array not found in local verifier')
  process.exit(1)
}

const localTests = localMatch[1]
  .split(/\r?\n/)
  .map((line) => line.trim())
  .filter((line) => line && !line.startsWith('#'))

if (localTests.some((name) => !/^[0-9][A-Za-z0-9_-]+$/.test(name))) {
  console.error('[db-test-parity] FAIL: invalid test name in local db_specs array')
  process.exit(1)
}

const databaseStart = workflow.indexOf('\n  database-tests:')
const databaseEnd = workflow.indexOf('\n  edge-functions:', databaseStart)
if (databaseStart < 0 || databaseEnd < 0) {
  console.error('[db-test-parity] FAIL: database-tests job boundary not found')
  process.exit(1)
}

const databaseJob = workflow.slice(databaseStart, databaseEnd)
const workflowTests = [...databaseJob.matchAll(/-f tests\/database\/([A-Za-z0-9_-]+)\.sql/g)]
  .map((match) => match[1])
  .filter((name) => name !== 'ci_shim')

const expected = [...localTests, '06_payment_e2e_closeout']
const duplicates = (values) => values.filter((value, index) => values.indexOf(value) !== index)
const duplicateNames = [...new Set([...duplicates(localTests), ...duplicates(workflowTests)])]
const missingFiles = expected.filter((name) => !existsSync(join(root, 'tests/database', name + '.sql')))

if (duplicateNames.length || missingFiles.length || expected.join('\n') !== workflowTests.join('\n')) {
  console.error('[db-test-parity] FAIL: local and GitHub Actions database suites differ')
  if (duplicateNames.length) console.error('Duplicate tests:', duplicateNames.join(', '))
  if (missingFiles.length) console.error('Missing SQL files:', missingFiles.join(', '))
  console.error('Local + payment:', expected.join(', '))
  console.error('GitHub Actions:', workflowTests.join(', '))
  process.exit(1)
}

if (workflowTests.at(-1) !== '06_payment_e2e_closeout') {
  console.error('[db-test-parity] FAIL: payment verification must be the final database test')
  process.exit(1)
}

console.log(`[db-test-parity] PASS: ${workflowTests.length} database tests match in exact order; payment is last.`)
