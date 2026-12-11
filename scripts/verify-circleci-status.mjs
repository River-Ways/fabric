#!/usr/bin/env node
/**
 * Read completed CircleCI commit statuses from GitHub before allowing the
 * manually invoked acquisition-readiness gate to certify CI evidence.
 */
import { writeFile } from 'node:fs/promises'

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
  if (typeof status.target_url !== 'string') fail(`${context} has no CircleCI workflow URL`)
  let target
  try {
    target = new URL(status.target_url)
  } catch {
    fail(`${context} has an invalid CircleCI workflow URL`)
  }
  if (target.protocol !== 'https:' || target.hostname !== 'app.circleci.com' || target.username || target.password) {
    fail(`${context} does not link to the trusted CircleCI host`)
  }
  // Do not persist or export API-provided URLs or timestamps. They are
  // unnecessary for the pass/fail proof and are untrusted network data.
  return { context, state: 'success' }
})

const evidence = { repository, sha, statuses }
await writeFile('circleci-status-evidence.json', `${JSON.stringify(evidence, null, 2)}\n`, 'utf8')
if (process.env.GITHUB_ENV) {
  await writeFile(process.env.GITHUB_ENV, [
    'AVENIZE_CIRCLECI_STATUS_STATE=success',
    `AVENIZE_CIRCLECI_STATUS_CONTEXT=${requiredContexts.join(',')}`,
    `AVENIZE_CIRCLECI_STATUS_SHA=${sha}`,
    '',
  ].join('\n'), { flag: 'a' })
}
console.log(`PASS: both CircleCI jobs succeeded for ${sha.slice(0, 12)}.`)
