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

export function summarizeChecks(checkRuns, { truncated = false } = {}) {
  if (!Array.isArray(checkRuns)) throw new TypeError('checkRuns must be an array')
  const checks = checkRuns.map((check) => ({
    name: String(check?.name || 'unnamed-check'),
    status: check?.status || 'unknown',
    conclusion: check?.conclusion || null,
    started_at: check?.started_at || null,
    completed_at: check?.completed_at || null,
    details_url: check?.details_url || null,
  }))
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
  if (failed.length) status = 'FAIL'
  else if (pending.length) status = 'BLOCKED'
  else if (!truncated && checks.length && unverified.length === 0 && successful.length === checks.length) status = 'PASS'
  return {
    status,
    total: checks.length,
    pending: pending.length,
    failed: failed.length,
    unverified: unverified.length,
    truncated,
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
