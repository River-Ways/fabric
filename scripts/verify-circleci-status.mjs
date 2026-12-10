#!/usr/bin/env node
/**
 * Read the completed CircleCI commit status from GitHub before allowing the
 * manually invoked acquisition-readiness gate to certify CI evidence.
 */
import { appendFile, writeFile } from 'node:fs/promises'

const repository = (process.env.GITHUB_REPOSITORY ?? '').trim()
const token = (process.env.GITHUB_TOKEN ?? '').trim()
const sha = (process.env.AVENIZE_TARGET_SHA ?? '').trim()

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

const circleci = (payload.statuses ?? []).find((item) => item.context === 'ci/circleci: verify')
if (!circleci) fail('No ci/circleci: verify status exists for the requested commit')
if (circleci.state !== 'success') fail(`CircleCI status is "${circleci.state}", not success`)
if (typeof circleci.target_url !== 'string' || !circleci.target_url.startsWith('https://app.circleci.com/')) {
  fail('The successful CircleCI status does not link to an authenticated CircleCI workflow')
}

const evidence = {
  repository,
  sha,
  context: circleci.context,
  state: circleci.state,
  target_url: circleci.target_url,
  updated_at: circleci.updated_at,
}
await writeFile('circleci-status-evidence.json', `${JSON.stringify(evidence, null, 2)}\n`, 'utf8')
if (process.env.GITHUB_ENV) {
  await appendFile(process.env.GITHUB_ENV, [
    'AVENIZE_CIRCLECI_STATUS_STATE=success',
    `AVENIZE_CIRCLECI_STATUS_CONTEXT=${circleci.context}`,
    `AVENIZE_CIRCLECI_STATUS_SHA=${sha}`,
    `AVENIZE_CIRCLECI_STATUS_URL=${circleci.target_url}`,
    '',
  ].join('\n'))
}
console.log(`PASS: completed CircleCI verification succeeded for ${sha.slice(0, 12)}.`)
