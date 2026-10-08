#!/usr/bin/env node
/**
 * Detect the "no runner was allocated" failure mode before it is mistaken for a
 * code failure.
 *
 * A job that fails before runner allocation reports `failure` exactly like a
 * job that ran and failed. The only field that distinguishes them is
 * `runner_id`: it is 0 (with empty `runner_name` and zero steps) when no runner
 * ever picked the job up.
 *
 * This script inspects the most recent completed runs of a workflow and exits
 * non-zero only when the evidence shows allocation is broken. It is advisory:
 * a healthy repository, a missing token, or an API error never fails the build.
 *
 * Usage:
 *   node scripts/check-ci-runner-health.mjs [--workflow ci.yml] [--sample 5]
 *
 * Exit codes:
 *   0  allocation appears healthy, or could not be determined (never blocks)
 *   1  recent jobs consistently show runner_id=0 with zero steps
 */

const API = 'https://api.github.com'

const args = process.argv.slice(2)
const readFlag = (name, fallback) => {
  const i = args.indexOf(name)
  return i !== -1 && args[i + 1] ? args[i + 1] : fallback
}

const workflow = readFlag('--workflow', process.env.CI_HEALTH_WORKFLOW || 'ci.yml')
const sample = Number.parseInt(readFlag('--sample', '5'), 10)

const repo = process.env.GITHUB_REPOSITORY
const token = process.env.GITHUB_TOKEN

const log = (msg) => console.log(`[ci-runner-health] ${msg}`)

async function api(path) {
  const res = await fetch(`${API}${path}`, {
    headers: {
      Accept: 'application/vnd.github+json',
      Authorization: `Bearer ${token}`,
      'X-GitHub-Api-Version': '2022-11-28',
    },
  })
  if (!res.ok) {
    throw new Error(`${path} -> HTTP ${res.status}`)
  }
  return res.json()
}

function accountActionRequired() {
  console.error('')
  console.error('='.repeat(72))
  console.error('NO GITHUB RUNNER WAS ALLOCATED - this is not a code failure.')
  console.error('='.repeat(72))
  console.error('')
  console.error('Every sampled job reported runner_id=0 with zero executed steps,')
  console.error('which means the workflow never ran. Code, workflow syntax and')
  console.error('labels are not the cause.')
  console.error('')
  console.error('Required account-level action:')
  console.error('  1. Settings -> Billing and plans -> Plans and usage: confirm the')
  console.error('     Actions spending limit is not $0 and the quota state.')
  console.error('  2. Account Settings -> Actions -> General: confirm Actions is')
  console.error('     enabled at the account level, not only the repository level.')
  console.error('  3. Re-run .github/workflows/runner-probe.yml (single job, no')
  console.error('     dependencies) to confirm recovery.')
  console.error('')
  console.error('Evidence: docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md')
  console.error('')
}

async function main() {
  if (!repo || !token) {
    log('GITHUB_REPOSITORY or GITHUB_TOKEN unavailable; skipping check.')
    return 0
  }

  let runs
  try {
    const data = await api(
      `/repos/${repo}/actions/workflows/${workflow}/runs?per_page=${sample}`,
    )
    runs = (data.workflow_runs || []).filter((r) => r.status === 'completed')
  } catch (err) {
    log(`could not read workflow runs (${err.message}); skipping check.`)
    return 0
  }

  if (runs.length === 0) {
    log(`no completed runs for ${workflow}; nothing to assess.`)
    return 0
  }

  let allocated = 0
  let unallocated = 0

  for (const run of runs) {
    let jobs
    try {
      jobs = await api(`/repos/${repo}/actions/runs/${run.id}/jobs`)
    } catch {
      continue
    }
    for (const job of jobs.jobs || []) {
      // Skipped jobs are not evidence either way.
      if (job.conclusion === 'skipped') continue
      if (job.runner_id) allocated += 1
      else if ((job.steps || []).length === 0) unallocated += 1
    }
  }

  log(`${workflow}: ${allocated} job(s) allocated, ${unallocated} unallocated.`)

  if (allocated === 0 && unallocated > 0) {
    accountActionRequired()
    return 1
  }

  if (unallocated > 0) {
    log('some jobs were not allocated, but runners are working; continuing.')
  } else {
    log('runner allocation appears healthy.')
  }
  return 0
}

main()
  .then((code) => process.exit(code))
  .catch((err) => {
    // Never block the build on a diagnostic failure.
    log(`unexpected error (${err.message}); skipping check.`)
    process.exit(0)
  })
