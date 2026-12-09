const repository = process.env.GITHUB_REPOSITORY
const releaseSha = process.env.RELEASE_SHA
const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN

const requiredWorkflows = [
  'Avenize Release Evidence',
  'CI',
  'Schema Drift Check',
  'Avenize Cloudflare PR Preview',
  'Avenize Operationalization',
  'Avenize Launch Security',
  'ASAL-5 Security Gate',
  'Avenize Brand Constitution',
  'UX Tests',
  'Dependency Review',
  'Avenize Chain Verification',
  'Capability Foundation Gate',
]

function stop(message) {
  console.error(`RELEASE BLOCKED: ${message}`)
  process.exit(1)
}

if (!repository || !/^[^/]+\/[^/]+$/.test(repository)) stop('GITHUB_REPOSITORY is missing or invalid')
if (!releaseSha || !/^[0-9a-f]{40}$/i.test(releaseSha)) stop('RELEASE_SHA must be the full 40-character commit SHA')
if (!token) stop('GH_TOKEN or GITHUB_TOKEN is required to inspect release evidence')

const headers = {
  Accept: 'application/vnd.github+json',
  Authorization: `Bearer ${token}`,
  'X-GitHub-Api-Version': '2022-11-28',
}

async function github(path) {
  const response = await fetch(`https://api.github.com/repos/${repository}${path}`, { headers })
  if (!response.ok) {
    const body = await response.text()
    stop(`GitHub API returned HTTP ${response.status} for ${path}: ${body.slice(0, 500)}`)
  }
  return response.json()
}

const associatedPulls = await github(`/commits/${releaseSha}/pulls?per_page=100`)
const mergedPull = associatedPulls.find((pr) =>
  pr.merged_at &&
  pr.base?.ref === 'main' &&
  (pr.merge_commit_sha === releaseSha || pr.merge_commit_sha?.toLowerCase() === releaseSha.toLowerCase())
)

if (!mergedPull) {
  stop(`commit ${releaseSha} is not the merge commit of a merged PR targeting main`)
}

console.log(`Merged PR: #${mergedPull.number} — ${mergedPull.title}`)
console.log(`PR head SHA: ${mergedPull.head.sha}`)
console.log('Checking required workflow evidence on that exact PR head...')

const runsResponse = await github(`/actions/runs?head_sha=${mergedPull.head.sha}&event=pull_request&per_page=100`)
const runs = runsResponse.workflow_runs || []
const failures = []

for (const workflowName of requiredWorkflows) {
  const candidates = runs
    .filter((run) => run.name === workflowName && run.head_sha === mergedPull.head.sha)
    .sort((a, b) => {
      const attempt = (b.run_attempt || 1) - (a.run_attempt || 1)
      return attempt || new Date(b.created_at).getTime() - new Date(a.created_at).getTime()
    })

  const latest = candidates[0]
  if (!latest) {
    failures.push(`${workflowName}: no run found for PR head SHA`)
    console.error(`BLOCKED ${workflowName}: missing`)
    continue
  }

  if (latest.status !== 'completed' || latest.conclusion !== 'success') {
    failures.push(`${workflowName}: status=${latest.status}, conclusion=${latest.conclusion || 'none'}`)
    console.error(`BLOCKED ${workflowName}: ${latest.status} / ${latest.conclusion || 'no conclusion'}`)
    continue
  }

  console.log(`PASS ${workflowName} (run #${latest.run_number}, attempt ${latest.run_attempt || 1})`)
}

if (failures.length) {
  stop(`${failures.length} required release workflow(s) are missing or not successful:\n- ${failures.join('\n- ')}`)
}

console.log(`RELEASE EVIDENCE PASS: all ${requiredWorkflows.length} required workflows succeeded for merged PR #${mergedPull.number}.`)
