#!/usr/bin/env node
/**
 * Keep scheduled GitHub Actions burn inside the free allowance.
 *
 * The account is GitHub Free: 2,000 included minutes/month on a private repo,
 * with a $0 spending limit. GitHub documents that once the quota is used up
 * and no payment method is on file, "usage is blocked" — no runner is
 * allocated and every workflow fails with runner_id=0 and zero steps. That is
 * exactly the outage this guard exists to prevent recurring.
 *
 * Only SCHEDULED runs are budgeted here. A cron-triggered run is never a
 * required status check, so reducing its frequency cannot deadlock a pull
 * request. Push/pull_request triggers are deliberately out of scope: without
 * branch-protection visibility, removing one could leave a required check
 * permanently "Expected" and block every PR.
 *
 * Usage:
 *   node scripts/check-ci-burn-budget.mjs [--budget 60]
 *
 * Exit codes:
 *   0  within budget
 *   1  scheduled burn exceeds the budget
 */

import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'

const WORKFLOW_DIR = '.github/workflows'

// The default budget is 60 minutes/day: 60 × 30 = 1,800 minutes/month,
// leaving 200 minutes of headroom below the 2,000-minute private-repo allowance.
// Estimate billed minutes per job, not per workflow. GitHub rounds each job
// up to the nearest whole minute; multi-job workflows run jobs in parallel but
// each job still consumes its own allowance. Two minutes/job is a deliberately
// conservative planning estimate, not a claim about actual historical usage.
const MINUTES_PER_JOB = 2

function scheduledJobCount(workflowText) {
  const jobsMarker = /^jobs:\s*$/m.exec(workflowText)
  if (!jobsMarker) return 1
  const tail = workflowText.slice(jobsMarker.index + jobsMarker[0].length)
  const nextTopLevelKey = /^[A-Za-z][A-Za-z0-9_-]*:\s*$/m.exec(tail)
  const jobsBlock = nextTopLevelKey ? tail.slice(0, nextTopLevelKey.index) : tail
  const count = [...jobsBlock.matchAll(/^  [A-Za-z0-9_-]+:\s*$/gm)].length
  return Math.max(count, 1)
}

const args = process.argv.slice(2)
const budgetIdx = args.indexOf('--budget')
const BUDGET =
  budgetIdx !== -1 && args[budgetIdx + 1]
    ? Number.parseFloat(args[budgetIdx + 1])
    : 60

/**
 * Runs per day for a 5-field cron expression. Only the minute and hour fields
 * drive the daily rate; day/month/weekday restrict which days it fires.
 */
function runsPerDay(cron) {
  const f = cron.trim().split(/\s+/)
  if (f.length !== 5) return null
  const [minute, hour, dom, , dow] = f

  const span = (field, lo, hi) => {
    if (field === '*') return hi - lo + 1
    if (field.startsWith('*/')) {
      const n = Number.parseInt(field.slice(2), 10)
      return n > 0 ? Math.ceil((hi - lo + 1) / n) : 1
    }
    if (field.includes(',')) return field.split(',').length
    if (field.includes('-')) {
      const [a, b] = field.split('-')
      return Number.parseInt(b, 10) - Number.parseInt(a, 10) + 1
    }
    return 1
  }

  let perDay = span(hour, 0, 23) * span(minute, 0, 59)

  // A weekday restriction fires on that many days per week.
  if (dow !== '*') perDay = (perDay * span(dow, 0, 6)) / 7
  // A day-of-month restriction fires roughly monthly.
  if (dom !== '*') perDay /= 30

  return Math.max(perDay, 0)
}

function main() {
  const files = readdirSync(WORKFLOW_DIR).filter((f) => f.endsWith('.yml'))
  const offenders = []
  let totalPerDay = 0
  let estimatedMinutesPerDay = 0

  for (const file of files) {
    const text = readFileSync(join(WORKFLOW_DIR, file), 'utf8')
    const jobCount = scheduledJobCount(text)

    // Cheap extraction: cron lines appear as `- cron: '<expr>'`.
    // GitHub Actions accepts quoted and unquoted scalar cron values.
    // Ignore comments in unquoted values and never silently skip a valid schedule.
    const crons = [
      ...text.matchAll(/^\s*-\s*cron:\s*(?:'([^']+)'|"([^"]+)"|([^#\r\n]+?))\s*(?:#.*)?$/gm),
    ].map((m) => (m[1] ?? m[2] ?? m[3]).trim())
    if (crons.length === 0) continue

    // Scheduled runs only. A workflow that also has push triggers still
    // schedules, so its cron cost counts.
    for (const cron of crons) {
      const perDay = runsPerDay(cron)
      if (perDay === null) continue
      totalPerDay += perDay
      estimatedMinutesPerDay += perDay * jobCount * MINUTES_PER_JOB
      // Flag any single schedule firing more than 8x/day (≈ every 3 hours).
      if (perDay > 8) offenders.push({ file, cron, perDay })
    }
  }

  const estimatedMinutes = estimatedMinutesPerDay
  const monthlyEstimate = estimatedMinutes * 30

  console.log(
    `[ci-burn] scheduled runs/day: ${totalPerDay.toFixed(1)} ` +
      `(~${estimatedMinutes.toFixed(0)} billed min/day, ~${monthlyEstimate.toFixed(0)} billed min/month)`,
  )
  console.log(`[ci-burn] budget: ${BUDGET} min/day (2000 min/month allowance)`)

  let failed = false

  if (offenders.length > 0) {
    console.error('')
    console.error('[ci-burn] FAIL: schedule fires more than 8x/day:')
    for (const o of offenders) {
      console.error(
        `  ${o.file}  '${o.cron}'  ~${o.perDay.toFixed(1)} runs/day`,
      )
    }
    console.error('')
    console.error(
      'High-frequency cron on a private repo exhausted the free Actions',
    )
    console.error(
      'allowance and blocked runner allocation for every workflow. Use a',
    )
    console.error(
      'coarser cadence, or run the check in-database via pg_cron (no minutes).',
    )
    failed = true
  }

  if (estimatedMinutes > BUDGET) {
    console.error('')
    console.error(
      `[ci-burn] FAIL: estimated ${estimatedMinutes.toFixed(0)} min/day exceeds the ${BUDGET} min/day budget.`,
    )
    failed = true
  }

  if (failed) {
    console.error('')
    console.error(
      'Evidence: docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md',
    )
    return 1
  }

  console.log('[ci-burn] OK: scheduled burn is within budget.')
  return 0
}

process.exit(main())
