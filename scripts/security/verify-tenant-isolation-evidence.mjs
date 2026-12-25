const repo = process.env.GITHUB_REPOSITORY
const sha = process.env.GITHUB_PR_HEAD_SHA || process.env.GITHUB_SHA
const token = process.env.GH_TOKEN || process.env.GITHUB_TOKEN
const event = process.env.GITHUB_EVENT_NAME

if (event !== 'pull_request') {
  console.log('SKIP exact-SHA PR evidence lookup outside pull_request events')
  process.exit(0)
}
if (!repo || !sha || !token || !/^[0-9a-f]{40}$/i.test(sha)) {
  console.error('Missing repository, a valid pull-request head SHA, or GH_TOKEN')
  process.exit(1)
}

const api = `https://api.github.com/repos/${repo}`
const headers = {
  Authorization: `Bearer ${token}`,
  Accept: 'application/vnd.github+json',
  'X-GitHub-Api-Version': '2022-11-28',
}

async function getJson(url) {
  const response = await fetch(url, { headers })
  if (!response.ok) {
    const body = await response.text()
    throw new Error(`GitHub API ${response.status}: ${body.slice(0, 400)}`)
  }
  return response.json()
}

async function latestRunNamed(name) {
  const data = await getJson(`${api}/actions/runs?head_sha=${sha}&per_page=100`)
  return (data.workflow_runs ?? [])
    .filter((run) => run.name === name && run.head_sha === sha)
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at))[0] ?? null
}

async function jobConclusions(run) {
  if (!run) return null
  const data = await getJson(`${api}/actions/runs/${run.id}/jobs?per_page=100`)
  return new Map((data.jobs ?? []).map((job) => [job.name, job.conclusion]))
}

const deadline = Date.now() + 12 * 60 * 1000
let evidence = null

while (Date.now() < deadline) {
  try {
    const chainRun = await latestRunNamed('Avenize Chain Verification')
    const schemaRun = await latestRunNamed('Schema Drift Check')
    const chainJobs = await jobConclusions(chainRun)
    const schemaJobs = await jobConclusions(schemaRun)

    const chainOk = chainJobs
      && chainJobs.get('Fresh database migration chain') === 'success'
      && chainJobs.get('Security invariants') === 'success'
    const schemaOk = schemaJobs && schemaJobs.get('migration-test') === 'success'

    if (chainOk && schemaOk) {
      evidence = {
        sha,
        chainRunId: chainRun.id,
        chainConclusion: chainRun.conclusion,
        schemaRunId: schemaRun.id,
        schemaConclusion: schemaRun.conclusion,
      }
      break
    }

    console.log(
      `Waiting for exact-SHA database evidence: chain=${chainRun?.status ?? 'not found'}, `
      + `schema=${schemaRun?.status ?? 'not found'}`,
    )
  } catch (error) {
    console.log(`Evidence lookup will retry: ${error.message}`)
  }
  await new Promise((resolve) => setTimeout(resolve, 15000))
}

if (!evidence) {
  console.error('Exact-SHA tenant/RLS evidence did not complete successfully within 12 minutes')
  process.exit(1)
}

const envPath = process.env.GITHUB_ENV
if (!envPath) {
  console.error('GITHUB_ENV is unavailable')
  process.exit(1)
}
const { appendFileSync } = await import('node:fs')
appendFileSync(envPath, 'AVENIZE_TENANT_ISOLATION_VERIFIED=1\n')

const summary = [
  '### Exact-SHA security evidence',
  `- SHA: ${sha}`,
  `- Avenize Chain Verification: run ${evidence.chainRunId} — database migration chain and security invariants passed.`,
  `- Schema Drift Check: run ${evidence.schemaRunId} — migration-test (including cross-module journeys) passed.`,
  '- The schema-drift migration-test job includes the RLS attack suite, cross-module journey suite, and RPC authorization audit.',
  '- This evidence does not certify every application route or mass-assignment allowlist; those controls remain separate audit requirements.',
  '- Evidence applies to this exact pull-request head; generated-artifact jobs are evaluated separately.',
].join('\n') + '\n'
if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, summary)

console.log(summary)
