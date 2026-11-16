import { execFileSync } from 'node:child_process'

export function getBuildId({ required = false } = {}) {
  const githubSha = process.env.GITHUB_SHA?.trim()
  if (githubSha && /^[0-9a-f]{40}$/i.test(githubSha)) return githubSha

  try {
    const sha = execFileSync('git', ['rev-parse', 'HEAD'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim()
    if (/^[0-9a-f]{40}$/i.test(sha)) return sha
  } catch {
    // Local source archives may not include Git metadata; release builds may not.
  }

  if (required) {
    throw new Error('A release build requires GITHUB_SHA or Git commit metadata to identify its build.')
  }
  return 'local'
}
