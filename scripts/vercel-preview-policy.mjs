/**
 * Vercel Git deployment policy.
 *
 * Build only an actual pull-request Preview. Production, main, branch builds
 * without an open PR, and incomplete/missing Vercel metadata all skip.
 */
export function shouldBuildVercelPreview(env = {}) {
  const environment = env.VERCEL_ENV
  const branch = env.VERCEL_GIT_COMMIT_REF
  const pullRequestId = env.VERCEL_GIT_PULL_REQUEST_ID

  return (
    environment === 'preview' &&
    typeof branch === 'string' &&
    branch.length > 0 &&
    branch !== 'main' &&
    typeof pullRequestId === 'string' &&
    /^\d+$/.test(pullRequestId)
  )
}
