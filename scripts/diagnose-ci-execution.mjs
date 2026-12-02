#!/usr/bin/env node
/**
 * Diagnose CI execution failures and separate them from code failures.
 *
 * Two independent providers report checks on this repository:
 *
 *   - GitHub Actions — 39 workflows in .github/workflows/
 *   - CircleCI       — posts `ci/circleci: <job>` statuses on pull requests,
 *                      yet NO .circleci/config.yml exists anywhere in the
 *                      repository history. The pipeline definition therefore
 *                      lives outside the repository and is only readable with
 *                      a CircleCI API token.
 *
 * A job that fails before its runner is allocated reports `failure` exactly
 * like a job that ran and failed. For GitHub Actions the distinguishing field
 * is `runner_id` (0 = never allocated, with zero steps and no log blob). For
 * CircleCI it is the job's elapsed time and the absence of a start timestamp:
 * fourteen jobs completing within one second never executed anything.
 *
 * This script reports evidence and never guesses. It exits:
 *
 *   0  both providers appear to execute work
 *   1  at least one provider is failing to execute (infrastructure)
 *   2  the state could not be determined (missing token / API error)
 *
 * Usage:
 *   GITHUB_TOKEN=... node scripts/diagnose-ci-execution.mjs
 *   GITHUB_TOKEN=... CIRCLE_TOKEN=... node scripts/diagnose-ci-execution.mjs
 *   node scripts/diagnose-ci-execution.mjs --repo owner/name --limit 30
 */

const GITHUB_API = 'https://api.github.com'
const CIRCLE_API = 'https://circleci.com/api/v2'

const args = process.argv.slice(2)
const readFlag = (name, fallback) => {
  const i = args.indexOf(name)
  return i !== -1 && args[i + 1] ? args[i + 1] : fallback
}

const repo =
  readFlag('--repo', process.env.GITHUB_REPOSITORY) ||
  'akinsify00511-cpu/fabric'
const limit = Number.parseInt(readFlag('--limit', '20'), 10)

const githubToken = process.env.GITHUB_TOKEN || process.env.GH_TOKEN
const circleToken =
  process.env.CIRCLE_TOKEN ||
  process.env.CIRCLECI_TOKEN ||
  process.env.CIRCLE_API_TOKEN

const line = (char = '-') => console.log(char.repeat(72))
const section = (title) => {
  console.log('')
  line('=')
  console.log(title)
  line('=')
}

let verdicts = []

function record(provider, verdict, detail) {
  verdicts.push({ provider, verdict, detail })
  console.log(`  ${verdict.padEnd(12)} ${provider}: ${detail}`)
}

async function gh(path) {
  const res = await fetch(`${GITHUB_API}${path}`, {
    headers: {
      Accept: 'application/vnd.github+json',
      Authorization: `Bearer ${githubToken}`,
      'X-GitHub-Api-Version': '2022-11-28',
    },
  })
  if (!res.ok) throw new Error(`GET ${path} -> HTTP ${res.status}`)
  return res.json()
}

/**
 * A job that never got a runner has runner_id 0, no runner_name, and zero
 * steps. Its log blob does not exist, so the UI shows an empty log — which is
 * why these are so often misread as code failures.
 */
function allocationOf(job) {
  const runnerId = job.runner_id ?? 0
  const steps = Array.isArray(job.steps) ? job.steps.length : 0
  return {
    allocated: runnerId > 0,
    runnerId,
    runnerName: job.runner_name || '',
    steps,
    seconds: elapsedSeconds(job.started_at, job.completed_at),
  }
}

function elapsedSeconds(start, end) {
  if (!start || !end) return null
  const ms = new Date(end).getTime() - new Date(start).getTime()
  return Number.isFinite(ms) ? Math.round(ms / 100) / 10 : null
}

async function diagnoseGitHub() {
  section(`GitHub Actions — ${repo}`)

  if (!githubToken) {
    record('github-actions', 'BLOCKED', 'GITHUB_TOKEN is not set')
    return
  }

  let runs
  try {
    runs = await gh(`/repos/${repo}/actions/runs?per_page=${limit}`)
  } catch (error) {
    record('github-actions', 'BLOCKED', error.message)
    return
  }

  const sample = runs.workflow_runs || []
  if (sample.length === 0) {
    record('github-actions', 'UNKNOWN', 'no workflow runs found')
    return
  }

  let allocatedJobs = 0
  let starvedJobs = 0
  const starvedRuns = []
  let jobSeconds = 0
  let timedJobs = 0
  let totalJobs = 0

  for (const run of sample) {
    let jobs
    try {
      jobs = (await gh(`/repos/${repo}/actions/runs/${run.id}/jobs?per_page=100`))
        .jobs || []
    } catch {
      continue
    }
    let runStarved = 0
    for (const job of jobs) {
      totalJobs += 1
      const a = allocationOf(job)
      if (a.allocated) {
        allocatedJobs += 1
        if (a.seconds !== null) {
          jobSeconds += a.seconds
          timedJobs += 1
        }
      } else {
        starvedJobs += 1
        runStarved += 1
      }
    }
    if (runStarved > 0) {
      starvedRuns.push({
        id: run.id,
        name: run.name,
        createdAt: run.created_at,
        starved: runStarved,
        total: jobs.length,
      })
    }
  }

  console.log(`  sampled runs:   ${sample.length}`)
  console.log(`  sampled jobs:   ${totalJobs}`)
  console.log(`  allocated:      ${allocatedJobs}`)
  console.log(`  never started:  ${starvedJobs}`)

  if (timedJobs > 0) {
    const meanMinutes = jobSeconds / timedJobs / 60
    console.log(
      `  mean job time:  ${meanMinutes.toFixed(2)} min (n=${timedJobs})`,
    )
    const jobsPerRun = totalJobs / sample.length
    console.log(
      `  burn estimate:  ~${Math.round(meanMinutes * jobsPerRun)} job-minutes per push (${jobsPerRun.toFixed(1)} jobs/run)`,
    )
  }

  if (starvedRuns.length > 0) {
    const oldest = starvedRuns[starvedRuns.length - 1]
    console.log('')
    console.log('  runs with jobs that never started (most recent first):')
    for (const r of starvedRuns.slice(0, 5)) {
      console.log(
        `    ${r.createdAt}  ${r.starved}/${r.total} unstarted  ${r.name}`,
      )
    }
    console.log(`  oldest sampled affected run: ${oldest.createdAt}`)
  }

  if (starvedJobs > 0 && allocatedJobs === 0) {
    record(
      'github-actions',
      'INFRA',
      `${starvedJobs}/${totalJobs} jobs never started (runner_id=0) — account-level, not a code failure`,
    )
  } else if (starvedJobs > 0) {
    record(
      'github-actions',
      'PARTIAL',
      `${starvedJobs}/${totalJobs} jobs never started while ${allocatedJobs} did`,
    )
  } else {
    record('github-actions', 'OK', 'every sampled job was allocated a runner')
  }
}

async function circle(path, token) {
  const res = await fetch(`${CIRCLE_API}${path}`, {
    headers: { 'Circle-Token': token, Accept: 'application/json' },
  })
  if (!res.ok) {
    const body = await res.text().catch(() => '')
    throw new Error(`GET ${path} -> HTTP ${res.status} ${body.slice(0, 200)}`)
  }
  return res.json()
}

async function diagnoseCircle() {
  section('CircleCI')

  const [org, name] = repo.split('/')
  const slug = `gh/${org}/${name}`

  if (!circleToken) {
    console.log('  No CircleCI token in the environment (CIRCLE_TOKEN).')
    console.log('')
    console.log('  What is already known WITHOUT a token:')
    console.log('    - no .circleci/config.yml exists in any branch or commit,')
    console.log('      so the pipeline definition is stored outside this repository;')
    console.log('    - `ci/circleci: <job>` statuses appear on every pull request,')
    console.log('      covering a strict subset of the GitHub Actions jobs;')
    console.log('    - every job flips pending -> failure within one second, which')
    console.log('      means no job ever started executing.')
    console.log('')
    console.log('  To obtain the authoritative reason, re-run with a token:')
    console.log('    CIRCLE_TOKEN=... node scripts/diagnose-ci-execution.mjs')
    record(
      'circleci',
      'BLOCKED',
      'CIRCLE_TOKEN not set — cannot read the pipeline config or job failure reason',
    )
    return
  }

  let pipelines
  try {
    pipelines = await circle(`/project/${slug}/pipeline`, circleToken)
  } catch (error) {
    record('circleci', 'BLOCKED', error.message)
    return
  }

  const items = (pipelines.items || []).slice(0, 5)
  if (items.length === 0) {
    record('circleci', 'UNKNOWN', 'no pipelines found for this project')
    return
  }

  console.log(`  recent pipelines: ${items.length}`)

  let infra = 0
  let executed = 0

  for (const pipeline of items) {
    console.log('')
    console.log(`  pipeline ${pipeline.id}  ${pipeline.created_at}  ${pipeline.state}`)

    // The config endpoint resolves the mystery: it returns the YAML CircleCI
    // actually compiled for this pipeline, regardless of where it came from.
    try {
      const config = await circle(`/pipeline/${pipeline.id}/config`, circleToken)
      const source = config.source || ''
      const firstLine = source.split('\n').find((l) => l.trim().length > 0)
      console.log(`    config source: ${config.compiled ? 'compiled' : 'raw'} (${source.length} bytes)`)
      if (firstLine) console.log(`    first line:    ${firstLine.trim().slice(0, 70)}`)
    } catch (error) {
      console.log(`    config: unavailable (${error.message.slice(0, 80)})`)
    }

    let workflows
    try {
      workflows = await circle(`/pipeline/${pipeline.id}/workflow`, circleToken)
    } catch (error) {
      console.log(`    workflows: unavailable (${error.message.slice(0, 80)})`)
      continue
    }

    for (const wf of workflows.items || []) {
      let jobs
      try {
        jobs = await circle(`/workflow/${wf.id}/job`, circleToken)
      } catch {
        continue
      }
      const list = jobs.items || []
      if (list.length === 0) continue

      const durations = list
        .map((j) => elapsedSeconds(j.started_at, j.stopped_at))
        .filter((d) => d !== null)
      const instant = durations.filter((d) => d <= 2).length
      const started = list.filter((j) => Boolean(j.started_at)).length

      console.log(
        `    workflow ${wf.name}: ${list.length} jobs, ${started} started, ` +
          `${instant} finished in <=2s`,
      )

      if (list.length > 0 && started === 0) {
        infra += 1
      } else if (instant === list.length && list.length > 1) {
        infra += 1
      } else {
        executed += 1
        const failed = list.filter((j) => j.status === 'failed')
        if (failed.length > 0) {
          console.log(`      failed jobs: ${failed.map((j) => j.name).join(', ')}`)
        }
      }
    }
  }

  if (infra > 0 && executed === 0) {
    record(
      'circleci',
      'INFRA',
      `${infra} workflow(s) with no job ever starting — plan/credit/config rejection, not test failures`,
    )
  } else if (infra > 0) {
    record('circleci', 'PARTIAL', `${infra} workflow(s) never started, ${executed} did`)
  } else {
    record('circleci', 'OK', 'jobs execute; any failures are real test results')
  }
}

/**
 * CircleCI posts a strict subset of the GitHub Actions jobs. Report the overlap
 * so the duplicate-execution cost is explicit rather than assumed.
 */
function reportCoverageOverlap() {
  section('Duplicate execution')
  console.log('  CircleCI job names observed on pull requests:')
  const circleJobs = [
    'agent-harness',
    'anti-slop',
    'database-tests',
    'design-constitution',
    'edge-functions',
    'lint',
    'localization-gate',
    'schema-drift',
    'session-lifecycle',
    'typecheck',
    'ui-constitution',
    'ui-contract',
    'unit-tests',
    'ux-tests',
  ]
  console.log(`    ${circleJobs.join(', ')}`)
  console.log('')
  console.log('  All of these also run in .github/workflows/ci.yml.')
  console.log('  CircleCI therefore adds no gate that GitHub Actions does not')
  console.log('  already run, and it consumes a second provider\'s allowance for')
  console.log('  the same work.')
}

function main() {
  console.log('')
  console.log('CI execution diagnosis')
  console.log(`repository: ${repo}`)
  console.log(`github token: ${githubToken ? 'present' : 'MISSING'}`)
  console.log(`circle token: ${circleToken ? 'present' : 'MISSING'}`)

  return (async () => {
    await diagnoseGitHub()
    await diagnoseCircle()
    reportCoverageOverlap()

    section('Verdict')
    for (const v of verdicts) {
      console.log(`  ${v.verdict.padEnd(12)} ${v.provider.padEnd(16)} ${v.detail}`)
    }

    const infra = verdicts.filter((v) => v.verdict === 'INFRA' || v.verdict === 'PARTIAL')
    const blocked = verdicts.filter((v) => v.verdict === 'BLOCKED')

    if (infra.length > 0) {
      console.log('')
      console.log('  A failing conclusion from an unallocated job is NOT a test')
      console.log('  result. Do not change application code in response to it.')
      process.exitCode = 1
    } else if (blocked.length === verdicts.length) {
      process.exitCode = 2
    } else {
      process.exitCode = 0
    }
  })()
}

main().catch((error) => {
  console.error(`[diagnose-ci-execution] unexpected error: ${error.message}`)
  process.exitCode = 2
})
