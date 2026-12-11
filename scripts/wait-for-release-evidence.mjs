const repository = process.env.GITHUB_REPOSITORY
const headSha = process.env.RELEASE_PR_HEAD_SHA
const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN
const timeoutMs = Number(process.env.RELEASE_EVIDENCE_TIMEOUT_MS || 90 * 60 * 1000)
const pollMs = Number(process.env.RELEASE_EVIDENCE_POLL_MS || 20 * 1000)

const requiredWorkflows = [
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
  console.error(`RELEASE EVIDENCE FAILED: ${message}`)
  process.exit(1)
}

if (!repository || !/^[^/]+\/[^/]+$/.test(repository)) stop('GITHUB_REPOSITORY is missing or invalid')
if (!headSha || !/^[0-9a-f]{40}$/i.test(headSha)) stop('RELEASE_PR_HEAD_SHA must be a full 40-character SHA')
if (!token) stop('GH_TOKEN or GITHUB_TOKEN is required')

const headers = {
  Accept: 'application/vnd.github+json',
  Authorization: `Bearer ${token}`,
  'X-GitHub-Api-Version': '2022-11-28',
}

async function getRuns() {
  const url = `https://api.github.com/repos/${repository}/actions/runs?head_sha=${headSha}&event=pull_request&per_page=100`
  const response = await fetch(url, { headers })
  if (!response.ok) stop(`GitHub API returned HTTP ${response.status}: ${(await response.text()).slice(0, 500)}`)
  return (await response.json()).workflow_runs || []
}

function latestRun(runs, name) {
  return runs
    .filter((run) => run.name === name && run.head_sha === headSha)
    .sort((a, b) => {
      const attempt = (b.run_attempt || 1) - (a.run_attempt || 1)
      return attempt || new Date(b.created_at).getTime() - new Date(a.created_at).getTime()
    })[0]
}

const started = Date.now()
let lastReport = ''

while (Date.now() - started < timeoutMs) {
  const runs = await getRuns()
  const pending = []
  const failed = []
  const passed = []

  for (const name of requiredWorkflows) {
    const run = latestRun(runs, name)
    if (!run) {
      pending.push(`${name}: awaiting workflow run`)
    } else if (run.status !== 'completed') {
      pending.push(`${name}: ${run.status}`)
    } else if (run.conclusion !== 'success') {
      failed.push(`${name}: ${run.conclusion || 'no conclusion'} (run #${run.run_number})`)
    } else {
      passed.push(name)
    }
  }

  const report = [
    `Release evidence for PR head ${headSha}`,
    `Passed: ${passed.length}/${requiredWorkflows.length}`,
    ...passed.map((name) => `PASS ${name}`),
    ...pending.map((name) => `WAIT ${name}`),
    ...failed.map((name) => `FAIL ${name}`),
  ].join('\n')

  if (report !== lastReport) {
    console.log(report)
    lastReport = report
  }

  if (passed.length === requiredWorkflows.length) {
    console.log(`RELEASE EVIDENCE PASS: all ${requiredWorkflows.length} required workflows succeeded.`)
    process.exit(0)
  }
  // Wait for every required workflow to finish so one early failure does not
  // hide other independent blockers. Re-runs are picked up by latest attempt.
  if (pending.length === 0 && failed.length) {
    stop(`required workflow(s) failed:\n- ${failed.join('\n- ')}`)
  }

  await new Promise((resolve) => setTimeout(resolve, pollMs))
}

stop(`timed out after ${Math.round(timeoutMs / 60000)} minutes waiting for all required workflows to complete successfully`)
