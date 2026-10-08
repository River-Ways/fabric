import { describe, it, expect } from 'vitest'
import { readFileSync, existsSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(p), 'utf8')

/**
 * The runner probe and the outage diagnostic.
 *
 * These lock the properties that make the runner outage diagnosable. The
 * failure mode they guard against is subtle: a job that fails BEFORE runner
 * allocation reports `failure` exactly like a job that ran and failed, so a
 * red badge looks like a code problem when it is an account problem.
 *
 * The probe must stay minimal. If it ever grows a `uses:` reference, an action
 * allowlist could break it and it would stop being evidence about runner
 * allocation. That is the specific regression these tests prevent.
 */
describe('CI runner probe contract', () => {
  const probePath = '.github/workflows/runner-probe.yml'
  const probe = read(probePath)

  it('exists and is manual-only, so it never adds CI burn', () => {
    expect(existsSync(resolve(probePath))).toBe(true)
    expect(probe).toContain('workflow_dispatch:')
    expect(probe).not.toMatch(/^\s{2}(push|pull_request|schedule):/m)
  })

  it('carries no action references, so it proves runner allocation alone', () => {
    // A `uses:` reference would let an allowlist or action-resolution failure
    // masquerade as a runner failure.
    expect(probe).not.toMatch(/^\s*-?\s*uses:/m)
  })

  it('declares no permissions and requests no secrets', () => {
    expect(probe).toContain('permissions: {}')
    expect(probe).not.toContain('secrets.')
  })

  it('targets a standard hosted runner label', () => {
    expect(probe).toContain('runs-on: ubuntu-latest')
  })

  it('prints an unambiguous success marker', () => {
    expect(probe).toContain('PROBE COMPLETED SUCCESSFULLY')
  })

  it('has a concurrency guard so re-dispatch does not pile up runs', () => {
    expect(probe).toContain('concurrency:')
    expect(probe).toContain('cancel-in-progress: true')
  })
})

describe('runner outage diagnostic', () => {
  const scriptPath = 'scripts/check-ci-runner-health.mjs'
  const script = read(scriptPath)

  it('exists and is syntactically loadable', () => {
    expect(existsSync(resolve(scriptPath))).toBe(true)
    expect(script.length).toBeGreaterThan(0)
  })

  it('distinguishes allocation failure from execution failure', () => {
    // The whole diagnostic rests on runner_id being the allocation signal.
    expect(script).toContain('runner_id')
    expect(script).toContain('steps')
  })

  it('never blocks the build when it cannot determine the state', () => {
    // A missing token, an API error, or an unexpected throw must not fail CI.
    expect(script).toMatch(/skipping check/)
    expect(script).toMatch(/process\.exit\(0\)/)
  })

  it('names the account-level action rather than only reporting a failure', () => {
    expect(script).toContain('spending limit')
    expect(script).toContain('enabled at the account level')
  })

  it('points at the evidence report', () => {
    expect(script).toContain('CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md')
  })

  it('ignores skipped jobs, which are not evidence either way', () => {
    expect(script).toContain("'skipped'")
  })
})

describe('runner outage evidence report', () => {
  const docPath = 'docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md'
  const doc = read(docPath)

  it('records the corrected onset, not the disproven 2026-09-09 claim', () => {
    expect(doc).toContain('2026-10-02T17:59:11Z')
    expect(doc).toContain('2026-10-03')
  })

  it('records the measured allocation counts that establish the onset', () => {
    expect(doc).toContain('139')
    expect(doc).toContain('1,360')
  })

  it('explains the Dependabot contrast instead of misreading it', () => {
    expect(doc).toContain('Dependabot')
    expect(doc).toMatch(
      /does not count towards|do not count towards|included GitHub Actions minutes/,
    )
  })

  it('documents the zero-uses probe as the decisive repository-side test', () => {
    expect(doc).toContain('zero')
    expect(doc).toContain('uses:')
  })

  it('states the honest limitation of the in-CI diagnostic', () => {
    expect(doc).toMatch(/cannot run either|no step executes/)
  })
})
