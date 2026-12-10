#!/usr/bin/env node
/**
 * Read completed CircleCI commit statuses from GitHub before allowing the
 * manually invoked acquisition-readiness gate to certify CI evidence.
 */
import { appendFile, writeFile } from 'node:fs/promises'

const repository = (process.env.GITHUB_REPOSITORY ?? '').trim()
const token = (process.env.GITHUB_TOKEN ?? '').trim()
const sha = (process.env.AVENIZE_TARGET_SHA ?? '').trim()
const requiredContexts = ['ci/circleci: verify', 'ci/circleci: python-contracts']

function fail(message) {
  console.error(`FAIL: ${message}`)
  process.exit(1)
}

if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(repository)) fail('GITHUB_REPOSITORY is missing or malformed')
if (!/^[0-9a-f]{40}$/i.test(sha)) fail('AVENIZE_TARGET_SHA must be a full 40-character commit SHA')
if (!token) fail('GITHUB_TOKEN is required to read the commit status')

const response = await fetch(
  `https://api.github.com/repos/${repository}/commits/${sha}/status`,
  {
    headers: {
      Authorization: `Bearer ${token}`,
      Accept: 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
    },
    signal: AbortSignal.timeout(15000),
  },
)
if (!response.ok) fail(`GitHub commit-status API returned HTTP ${response.status}`)

const payload = await response.json()
if (payload.sha !== sha) fail('GitHub returned a commit status for a different SHA')

const statuses = requiredContexts.map((context) => {
  const status = (payload.statuses ?? []).find((item) => item.context === context)
  if (!status) fail(`No ${context} status exists for the requested commit`)
  if (status.state !== 'success') fail(`${context} status is "${status.state}", not success`)
  if (typeof status.target_url !== 'string' || !status.target_url.startsWith('https://app.circleci.com/')) {
    fail(`${context} does not link to a CircleCI workflow`)
  }
  return {
    context,
    state: status.state,
    target_url: status.target_url,
    updated_at: status.updated_at,
  }
})

const evidence = { repository, sha, statuses }
await writeFile('circleci-status-evidence.json', `${JSON.stringify(evidence, null, 2)}\n`, 'utf8')
if (process.env.GITHUB_ENV) {
  await appendFile(process.env.GITHUB_ENV, [
    'AVENIZE_CIRCLECI_STATUS_STATE=success',
    `AVENIZE_CIRCLECI_STATUS_CONTEXT=${requiredContexts.join(',')}`,
    `AVENIZE_CIRCLECI_STATUS_SHA=${sha}`,
    `AVENIZE_CIRCLECI_STATUS_URL=${statuses[0].target_url}`,
    '',
  ].join('\n'))
}
console.log(`PASS: both CircleCI jobs succeeded for ${sha.slice(0, 12)}.`)
