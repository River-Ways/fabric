/** Pure status and domain helpers for the Avenize Godmode collector. */

const DOMAINS = new Set([
  'customer-experience',
  'security',
  'privacy',
  'reliability',
  'performance',
  'product',
  'ai-automation',
  'delivery',
])

export function domainFromLabels(labels = []) {
  if (!Array.isArray(labels)) throw new TypeError('labels must be an array')
  const values = labels.map((label) => typeof label === 'string' ? label : label?.name || '')
  return [...DOMAINS].filter((domain) => values.includes(domain))
}

export function isExactCommitSha(expectedSha, evidenceSha) {
  return typeof expectedSha === 'string' &&
    /^[a-f0-9]{40}$/i.test(expectedSha) &&
    typeof evidenceSha === 'string' &&
    /^[a-f0-9]{40}$/i.test(evidenceSha) &&
    expectedSha.toLowerCase() === evidenceSha.toLowerCase()
}

export function verifyCommitIdentity(expectedSha, commit) {
  if (!commit || typeof commit !== 'object' || Array.isArray(commit)) {
    return { valid: false, reason: 'commit evidence is missing or malformed', commit_sha: null, tree_sha: null }
  }
  const commitSha = commit.sha
  const treeSha = commit.commit?.tree?.sha || commit.tree?.sha
  if (!isExactCommitSha(expectedSha, commitSha)) {
    return { valid: false, reason: 'commit SHA does not match the requested SHA', commit_sha: commitSha || null, tree_sha: treeSha || null }
  }
  if (typeof treeSha !== 'string' || !/^[a-f0-9]{40}$/i.test(treeSha)) {
    return { valid: false, reason: 'commit tree SHA is missing or malformed', commit_sha: commitSha, tree_sha: null }
  }
  return { valid: true, reason: null, commit_sha: commitSha, tree_sha: treeSha }
}

export function summarizeChecks(checkRuns, { truncated = false, expectedSha = null } = {}) {
  if (!Array.isArray(checkRuns)) throw new TypeError('checkRuns must be an array')
  const checks = checkRuns.map((check) => ({
    name: String(check?.name || 'unnamed-check'),
    head_sha: check?.head_sha || null,
    status: check?.status || 'unknown',
    conclusion: check?.conclusion || null,
    started_at: check?.started_at || null,
    completed_at: check?.completed_at || null,
    details_url: check?.details_url || null,
  }))
  const identityMismatches = expectedSha === null ? [] : checks.filter((check) => !isExactCommitSha(expectedSha, check.head_sha)).map((check) => check.name)
  const pending = checks.filter((check) => check.status !== 'completed')
  const failed = checks.filter((check) =>
    check.status === 'completed' &&
    ['failure', 'cancelled', 'timed_out', 'action_required', 'stale', 'startup_failure'].includes(check.conclusion),
  )
  const unverified = checks.filter((check) =>
    check.status === 'completed' &&
    !['success', 'neutral'].includes(check.conclusion),
  )
  const successful = checks.filter((check) =>
    check.status === 'completed' &&
    ['success', 'neutral'].includes(check.conclusion),
  )
  let status = 'NOT VERIFIED'
  if (identityMismatches.length) status = 'NOT VERIFIED'
  else if (failed.length) status = 'FAIL'
  else if (pending.length) status = 'BLOCKED'
  else if (!truncated && checks.length && unverified.length === 0 && successful.length === checks.length) status = 'PASS'
  return {
    status,
    total: checks.length,
    pending: pending.length,
    failed: failed.length,
    unverified: unverified.length,
    truncated,
    expected_sha: expectedSha,
    identity_mismatches: identityMismatches,
    checks,
  }
}

/**
 * Detect a GitHub-hosted runner allocation failure.
 * Only classify it as BLOCKED when every failed job never received a runner
 * and no job executed a step. A real executed failure must remain FAIL.
 */
export function classifyRunnerAllocation(jobs) {
  if (!Array.isArray(jobs)) throw new TypeError('jobs must be an array')
  if (jobs.length === 0) return 'NOT VERIFIED'
  const failedJobs = jobs.filter((job) => job?.conclusion === 'failure')
  const noJobExecuted = jobs.every((job) => Array.isArray(job?.steps) && job.steps.length === 0)
  const allFailuresUnallocated = failedJobs.length > 0 && failedJobs.every((job) => job?.runner_id === 0)
  return noJobExecuted && allFailuresUnallocated ? 'BLOCKED' : 'NOT RUNNER BLOCKED'
}

const PRIORITY_LABELS = new Map([
  ['p0', 'P0'], ['priority:p0', 'P0'], ['priority-0', 'P0'], ['critical', 'P0'],
  ['p1', 'P1'], ['priority:p1', 'P1'], ['priority-1', 'P1'], ['high', 'P1'],
  ['p2', 'P2'], ['priority:p2', 'P2'], ['priority-2', 'P2'], ['medium', 'P2'],
  ['p3', 'P3'], ['priority:p3', 'P3'], ['priority-3', 'P3'], ['low', 'P3'],
])

export function priorityFromLabels(labels = []) {
  if (!Array.isArray(labels)) throw new TypeError('labels must be an array')
  const values = labels.map((label) => String(typeof label === 'string' ? label : label?.name || '').trim().toLowerCase())
  for (const priority of ['P0', 'P1', 'P2', 'P3']) {
    if (values.some((value) => PRIORITY_LABELS.get(value) === priority)) return priority
  }
  return 'UNKNOWN'
}

export function buildTopBlockers(issues = [], pullRequests = [], limit = 20) {
  if (!Array.isArray(issues) || !Array.isArray(pullRequests)) throw new TypeError('blocker inputs must be arrays')
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new RangeError('limit must be 1-100')
  const candidates = [
    ...issues.map((item) => ({ ...item, verification_status: null })),
    ...pullRequests.map((item) => ({ ...item, verification_status: item.verification?.status || 'NOT VERIFIED' })),
  ].filter((item) =>
    ['P0', 'P1'].includes(item.priority) ||
    (item.domains || []).some((domain) => ['security', 'privacy'].includes(domain)) ||
    ['FAIL', 'BLOCKED'].includes(item.verification_status),
  )
  const rank = { P0: 0, P1: 1, P2: 2, P3: 3, UNKNOWN: 4 }
  candidates.sort((a, b) =>
    (rank[a.priority] ?? 4) - (rank[b.priority] ?? 4) ||
    Number(['FAIL', 'BLOCKED'].includes(b.verification_status)) - Number(['FAIL', 'BLOCKED'].includes(a.verification_status)) ||
    String(a.title || '').localeCompare(String(b.title || '')),
  )
  return candidates.slice(0, limit).map((item) => ({
    kind: item.kind,
    number: item.number,
    title: item.title,
    url: item.url,
    priority: item.priority || 'UNKNOWN',
    domains: Array.isArray(item.domains) ? item.domains : [],
    verification_status: item.verification_status,
    updated_at: item.updated_at || null,
  }))
}

export function isValidPullRequestRecord(item) {
  return Boolean(item && typeof item === 'object' && !Array.isArray(item) &&
    isExactCommitSha(item.head?.sha, item.head?.sha) &&
    isExactCommitSha(item.base?.sha, item.base?.sha) &&
    typeof item.head?.ref === 'string' && typeof item.base?.ref === 'string')
}

export function extractCheckRunsResponse(response) {
  if (!response || typeof response !== 'object' || !Array.isArray(response.check_runs) ||
      !Number.isInteger(response.total_count) || response.total_count < 0) {
    throw new TypeError('invalid GitHub check-runs response')
  }
  return { rows: response.check_runs, totalCount: response.total_count }
}

export function extractWorkflowRunsResponse(response) {
  if (!response || typeof response !== 'object' || !Array.isArray(response.workflow_runs)) {
    throw new TypeError('invalid GitHub workflow-runs response')
  }
  return response.workflow_runs
}

export function extractWorkflowJobsResponse(response) {
  if (!response || typeof response !== 'object' || !Array.isArray(response.jobs)) {
    throw new TypeError('invalid GitHub workflow-jobs response')
  }
  return response.jobs
}

export function isWorkflowRunForCommit(run, expectedSha) {
  return Boolean(run && typeof run === 'object' && !Array.isArray(run) &&
    Number.isInteger(run.id) && run.conclusion === 'failure' &&
    isExactCommitSha(expectedSha, run.head_sha))
}
