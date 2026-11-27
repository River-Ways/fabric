const allowedKeys = new Set(['action', 'target_environment', 'target_branch', 'parallel_workstreams', 'check_suite'])
const suites = new Map([
  ['godmode_contracts', [
    'tests/godmode-portfolio.test.mjs',
    'tests/godmode-feedback-contract.test.mjs',
    'tests/godmode-journey-metrics.test.mjs',
    'tests/godmode-autonomy-policy.test.mjs',
    'tests/godmode-authorize-action.test.mjs',
    'tests/godmode-task-executor.test.mjs',
  ]],
])

export function validateGodmodeTask(task) {
  if (!task || typeof task !== 'object' || Array.isArray(task) || ![Object.prototype, null].includes(Object.getPrototypeOf(task))) {
    return { valid: false, errors: ['task must be a plain object'] }
  }
  const errors = []
  for (const key of Object.keys(task)) if (!allowedKeys.has(key)) errors.push(`unexpected field: ${key}`)
  if (task.action !== 'run_local_tests') errors.push('only run_local_tests is supported')
  if (!['local', 'isolated_ci'].includes(task.target_environment)) errors.push('target_environment must be local or isolated_ci')
  if (typeof task.target_branch !== 'string' || !/^(feat|fix|docs|test)\/[A-Za-z0-9._/-]+$/.test(task.target_branch)) errors.push('target_branch must be an isolated development branch')
  if (!Number.isInteger(task.parallel_workstreams) || task.parallel_workstreams < 1 || task.parallel_workstreams > 4) errors.push('parallel_workstreams must be 1-4')
  if (!suites.has(task.check_suite)) errors.push('check_suite is not allowlisted')
  return { valid: errors.length === 0, errors }
}

/** Require the actual checkout to match the branch named in the task request. */
export function validateGodmodeCheckoutBranch(task, currentBranch) {
  if (typeof task?.target_branch !== 'string' || typeof currentBranch !== 'string' || !currentBranch) {
    return { valid: false, errors: ['cannot verify the current checkout branch'] }
  }
  if (currentBranch !== task.target_branch) {
    return { valid: false, errors: ['current checkout branch does not match target_branch'] }
  }
  return { valid: true, errors: [] }
}

export function commandForGodmodeTask(task) {
  if (!validateGodmodeTask(task).valid) throw new TypeError('task is not valid')
  return { executable: process.execPath, args: ['--test', ...suites.get(task.check_suite)] }
}
