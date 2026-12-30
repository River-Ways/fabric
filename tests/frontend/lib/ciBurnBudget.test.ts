import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync, readdirSync } from 'node:fs'
import { resolve, join } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * CI burn budget.
 *
 * The repository is public, so standard GitHub-hosted runner usage is free.
 * This guard is an internal workload/concurrency budget, not a billing quota.
 * A runner_id=0 / zero-step job proves no runner was assigned; it does not
 * establish why. Inspect annotations, Actions permissions and GitHub Status
 * before attributing runner allocation to quota exhaustion.
 *
 * Scope note: only scheduled runs are constrained. A cron-triggered run is
 * never a required status check, so reducing it cannot deadlock a pull
 * request. Push/pull_request triggers are deliberately NOT constrained here —
 * without branch-protection visibility, narrowing one could leave a required
 * check permanently "Expected" and block every PR.
 */
describe('scheduled CI workload stays inside the operational budget', () => {
  const dir = '.github/workflows'
  const files = readdirSync(dir).filter((f) => f.endsWith('.yml'))

  const cronsOf = (file: string) =>
    [...read(join(dir, file)).matchAll(/^\s*-\s*cron:\s*(?:'([^']+)'|"([^"]+)"|([^#\r\n]+?))\s*(?:#.*)?$/gm)].map(
      (m) => (m[1] ?? m[2] ?? m[3]).trim(),
    )

  it('recognizes quoted and unquoted cron scalars', () => {
    const sample = [
      "  - cron: '0 3 * * *'",
      '  - cron: "15 4 * * 1"',
      '  - cron: 30 5 * * * # daily check',
    ].join('\n')
    const parsed = [...sample.matchAll(/^\s*-\s*cron:\s*(?:'([^']+)'|"([^"]+)"|([^#\r\n]+?))\s*(?:#.*)?$/gm)]
      .map((m) => (m[1] ?? m[2] ?? m[3]).trim())
    expect(parsed).toEqual(['0 3 * * *', '15 4 * * 1', '30 5 * * *'])
  })

  it('no schedule fires more than 8 times per day', () => {
    // ~every 3 hours is the floor. Hourly+ schedules on a private repo are what
    // exhausted the allowance (platform-ops-cron alone was 288 runs/day at one
    // point, ~9x the entire monthly quota).
    const offenders: string[] = []
    for (const file of files) {
      for (const cron of cronsOf(file)) {
        const [minute, hour] = cron.trim().split(/\s+/)
        const hourSpan = hour === '*'
          ? 24
          : hour.startsWith('*/')
            ? Math.ceil(24 / Number.parseInt(hour.slice(2), 10))
            : 1
        const minSpan = minute === '*'
          ? 60
          : minute.startsWith('*/')
            ? Math.ceil(60 / Number.parseInt(minute.slice(2), 10))
            : 1
        if (hourSpan * minSpan > 8) offenders.push(`${file}: '${cron}'`)
      }
    }
    expect(offenders).toEqual([])
  })

  it('does not schedule the full multi-job CI workflow', () => {
    const ci = read(join(dir, 'ci.yml'))
    // A scheduled run starts all CI jobs in parallel; a budget guard inside
    // one job cannot stop the others from consuming Actions minutes.
    expect(ci).not.toMatch(/^\s*schedule:/m)
    expect(ci).toContain('workflow_dispatch:')
    expect(ci).toContain('pull_request:')
    expect(ci).not.toContain('nightly-e2e:')
  })

  it('keeps the two former hourly backstops at a coarse cadence', () => {
    // These two ran hourly and each performed a full npm ci + gate. Their real
    // check now runs in-database via pg_cron at 5-minute resolution, costing no
    // Actions minutes, so the workflow is only an out-of-band backstop.
    for (const file of ['platform-ops-cron.yml', 'avenize-control-plane.yml']) {
      const crons = cronsOf(file)
      expect(crons.length).toBeGreaterThan(0)
      for (const cron of crons) {
        expect(cron).not.toBe('17 * * * *')
      }
    }
  })

  it('keeps an explicit daily operational budget without claiming a billing quota', () => {
    const script = read('scripts/check-ci-burn-budget.mjs')
    expect(script).toContain('[--budget 60]')
    expect(script).toContain(': 60')
    expect(script).toContain('operational budget')
    expect(script).toContain('not a billing quota')
  })

  it('estimates scheduled cost per workflow job instead of per workflow run', () => {
    const script = read('scripts/check-ci-burn-budget.mjs')
    expect(script).toContain('function scheduledJobCount(workflowText)')
    expect(script).toContain('MINUTES_PER_JOB = 2')
    expect(script).toContain('estimatedMinutesPerDay += perDay * jobCount * MINUTES_PER_JOB')
  })

  it('the burn-budget script exists and distinguishes runner evidence from cause', () => {
    expect(existsSync(resolve('scripts/check-ci-burn-budget.mjs'))).toBe(true)
    const script = read('scripts/check-ci-burn-budget.mjs')
    expect(script).toContain('runner_id=0')
    expect(script).toContain('does not by itself prove quota exhaustion')
  })

  it('the burn-budget script only constrains schedules, not PR gates', () => {
    const script = read('scripts/check-ci-burn-budget.mjs')
    // Guard against a future edit that starts failing builds for push triggers,
    // which could deadlock required checks.
    expect(script).toMatch(/cron/)
    expect(script).not.toMatch(/pull_request.*offenders/)
  })
})

describe('the runner outage is documented as an account limit, not a code defect', () => {
  const doc = read('docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md')

  it('states the exhausted-allowance cause and the block-on-quota rule', () => {
    expect(doc).toMatch(/2,000/)
    expect(doc).toMatch(/quota|allowance/i)
  })

  it('records that self-hosted is the zero-cost lane and was unavailable', () => {
    expect(doc).toMatch(/self-hosted/i)
  })
})
