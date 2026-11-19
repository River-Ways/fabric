import test from 'node:test'
import assert from 'node:assert/strict'
import { buildTopBlockers, classifyRunnerAllocation, domainFromLabels, extractCheckRunsResponse, extractWorkflowJobsResponse, extractWorkflowRunsResponse, isExactCommitSha, isValidPullRequestRecord, isWorkflowRunForCommit, priorityFromLabels, summarizeChecks, verifyCommitIdentity } from '../scripts/godmode-portfolio-lib.mjs'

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

const SHA_A = 'a'.repeat(40)
const SHA_B = 'b'.repeat(40)
const TREE_A = 'c'.repeat(40)

test('exact commit evidence requires matching full SHA values', () => {
  assert.equal(isExactCommitSha(SHA_A, SHA_A), true)
  assert.equal(isExactCommitSha(SHA_A, SHA_B), false)
  assert.equal(isExactCommitSha(SHA_A, 'a'.repeat(39)), false)
  assert.equal(isExactCommitSha(null, SHA_A), false)
})

test('commit identity binds the exact commit SHA to its tree SHA', () => {
  assert.deepEqual(verifyCommitIdentity(SHA_A, {
    sha: SHA_A,
    commit: { tree: { sha: TREE_A } },
  }), { valid: true, reason: null, commit_sha: SHA_A, tree_sha: TREE_A })
})

test('missing, malformed and mismatched commit identity fails closed', () => {
  assert.equal(verifyCommitIdentity(SHA_A, null).valid, false)
  assert.equal(verifyCommitIdentity(SHA_A, { sha: SHA_B, commit: { tree: { sha: TREE_A } } }).valid, false)
  assert.equal(verifyCommitIdentity(SHA_A, { sha: SHA_A, commit: { tree: { sha: 'bad' } } }).valid, false)
})

test('check evidence from a different commit cannot produce PASS or FAIL', () => {
  const result = summarizeChecks([
    { name: 'unit', head_sha: SHA_B, status: 'completed', conclusion: 'success' },
    { name: 'security', head_sha: SHA_A, status: 'completed', conclusion: 'failure' },
  ], { expectedSha: SHA_A })
  assert.equal(result.status, 'NOT VERIFIED')
  assert.deepEqual(result.identity_mismatches, ['unit'])
})

test('missing check SHA is not accepted as exact-SHA evidence', () => {
  const result = summarizeChecks([
    { name: 'unit', status: 'completed', conclusion: 'success' },
  ], { expectedSha: SHA_A })
  assert.equal(result.status, 'NOT VERIFIED')
  assert.deepEqual(result.identity_mismatches, ['unit'])
})

test('checks all bound to the requested SHA retain normal status rules', () => {
  const result = summarizeChecks([
    { name: 'unit', head_sha: SHA_A, status: 'completed', conclusion: 'success' },
    { name: 'lint', head_sha: SHA_A, status: 'completed', conclusion: 'success' },
  ], { expectedSha: SHA_A })
  assert.equal(result.status, 'PASS')
  assert.deepEqual(result.identity_mismatches, [])
})

test('priority uses only explicit approved labels', () => {
  assert.equal(priorityFromLabels([{ name: 'priority:P0' }]), 'P0')
  assert.equal(priorityFromLabels(['high']), 'P1')
  assert.equal(priorityFromLabels(['urgent-ish']), 'UNKNOWN')
  assert.throws(() => priorityFromLabels('P0'), TypeError)
})

test('top blockers rank explicit priority and preserve source links', () => {
  const result = buildTopBlockers([
    { kind: 'issue', number: 10, title: 'Security exposure', url: 'https://github.com/example/repo/issues/10', priority: 'P1', domains: ['security'] },
    { kind: 'issue', number: 11, title: 'Small UX improvement', url: 'https://github.com/example/repo/issues/11', priority: 'P3', domains: ['product'] },
  ], [
    { kind: 'pull_request', number: 12, title: 'Failed build', url: 'https://github.com/example/repo/pull/12', priority: 'P2', domains: ['delivery'], verification: { status: 'FAIL' } },
  ])
  assert.deepEqual(result.map((item) => item.number), [10, 12])
  assert.equal(result[0].url, 'https://github.com/example/repo/issues/10')
  assert.equal(result[1].verification_status, 'FAIL')
})

test('blocker ranking rejects malformed inputs and unsafe limits', () => {
  assert.throws(() => buildTopBlockers(null, []), TypeError)
  assert.throws(() => buildTopBlockers([], [], 0), RangeError)
})

test('malformed pull request records are excluded', () => {
  assert.equal(isValidPullRequestRecord(null), false)
  assert.equal(isValidPullRequestRecord({ head: { sha: 'bad', ref: 'feature' }, base: { sha: SHA_A, ref: 'main' } }), false)
  assert.equal(isValidPullRequestRecord({ head: { sha: SHA_A, ref: 'feature' }, base: { sha: SHA_B, ref: 'main' } }), true)
})

test('malformed GitHub check-run responses are rejected', () => {
  assert.throws(() => extractCheckRunsResponse(null), TypeError)
  assert.throws(() => extractCheckRunsResponse({ check_runs: [], total_count: -1 }), TypeError)
  assert.deepEqual(extractCheckRunsResponse({ check_runs: [{ name: 'lint' }], total_count: 1 }), { rows: [{ name: 'lint' }], totalCount: 1 })
})

test('malformed workflow-run and workflow-job responses are rejected', () => {
  assert.throws(() => extractWorkflowRunsResponse({ workflow_runs: null }), TypeError)
  assert.throws(() => extractWorkflowJobsResponse({ jobs: {} }), TypeError)
  assert.deepEqual(extractWorkflowRunsResponse({ workflow_runs: [] }), [])
  assert.deepEqual(extractWorkflowJobsResponse({ jobs: [] }), [])
})

test('workflow-run evidence must be a failed run on the exact commit', () => {
  assert.equal(isWorkflowRunForCommit(null, SHA_A), false)
  assert.equal(isWorkflowRunForCommit({ id: 1, conclusion: 'failure', head_sha: SHA_B }, SHA_A), false)
  assert.equal(isWorkflowRunForCommit({ id: 1, conclusion: 'success', head_sha: SHA_A }, SHA_A), false)
  assert.equal(isWorkflowRunForCommit({ id: 1, conclusion: 'failure', head_sha: SHA_A }, SHA_A), true)
})
