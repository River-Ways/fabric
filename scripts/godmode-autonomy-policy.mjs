/** Pure policy check. This module never performs the requested action. */
const branchPattern = /^(feat|fix|docs|test)\/[A-Za-z0-9._/-]+$/
const protectedBranches = new Set(['main', 'master', 'develop', 'production', 'release'])

export function evaluateGodmodeAction(policy, request) {
  if (!policy || typeof policy !== 'object' || !request || typeof request !== 'object') {
    return { allowed: false, status: 'DENIED', reason: 'policy and request must be objects' }
  }
  if (policy.schema_version !== 1 || policy.mode !== 'branch_only' ||
      !Array.isArray(policy.allowed_actions) || !Array.isArray(policy.denied_actions) ||
      !Array.isArray(policy.approval_required_actions) || !policy.limits) {
    return { allowed: false, status: 'DENIED', reason: 'policy is missing required controls' }
  }
  if (policy.denied_actions.includes(request.action)) {
    return { allowed: false, status: 'DENIED', reason: 'action is prohibited by policy' }
  }
  if (policy.approval_required_actions.includes(request.action)) {
    return { allowed: false, status: 'APPROVAL REQUIRED', reason: 'a separate explicit approval is required for this action' }
  }
  if (!policy.allowed_actions.includes(request.action)) {
    return { allowed: false, status: 'DENIED', reason: 'action is not on the allowlist' }
  }
  if (request.target_environment !== 'local' && request.target_environment !== 'isolated_ci') {
    return { allowed: false, status: 'DENIED', reason: 'only local or isolated CI environments are allowed' }
  }
  if (request.action !== 'inspect_repository' && request.action !== 'run_local_tests' && request.action !== 'write_evidence_artifact') {
    if (typeof request.target_branch !== 'string' || !branchPattern.test(request.target_branch) ||
        protectedBranches.has(request.target_branch.split('/')[0])) {
      return { allowed: false, status: 'DENIED', reason: 'writes must target an isolated feature, fix, docs or test branch' }
    }
  }
  if (request.writes_production === true || request.customer_data_access === true ||
      request.customer_communication === true || request.live_security_test === true ||
      request.paid_runner === true) {
    return { allowed: false, status: 'DENIED', reason: 'request exceeds the approved development boundary' }
  }
  const max = policy.limits.max_parallel_workstreams
  if (!Number.isInteger(request.parallel_workstreams) || request.parallel_workstreams < 1 ||
      !Number.isInteger(max) || request.parallel_workstreams > max || max > 4) {
    return { allowed: false, status: 'DENIED', reason: 'parallel workstream limit is missing or exceeded' }
  }
  if (policy.limits.paid_runners !== false || policy.limits.production_access !== false ||
      policy.limits.customer_data_access !== false || policy.limits.customer_communication !== false) {
    return { allowed: false, status: 'DENIED', reason: 'policy enables a prohibited capability' }
  }
  return { allowed: true, status: 'ALLOWED', reason: 'request fits the branch-only development policy' }
}
