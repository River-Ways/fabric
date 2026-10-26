import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, writeFileSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { resolve, join } from 'node:path'

const ROOT = resolve(__dirname, '../../..')

/**
 * Defect A — the convergence planner crashed on a SCHEMA_DEFECT column.
 *
 * `verify_production_columns.py` classifies every drifted column as either
 * DEPLOYMENT_DRIFT (a committed migration defines it) or SCHEMA_DEFECT (no
 * migration ever does), and emits `"defined_in": null` for the latter. The
 * planner fed that null straight into `MIGRATIONS / name`:
 *
 *   TypeError: unsupported operand type(s) for /: 'PosixPath' and 'NoneType'
 *
 * so ONE column with no migration behind it crashed the entire plan and no
 * apply set was produced. The obvious "fix" — `c["defined_in"] or ""` — is
 * worse: it drops the most serious finding class silently. The planner must
 * surface a SCHEMA_DEFECT as a plan item that no migration can repair.
 */
function runPlanner(report: unknown): { stdout: string; status: number } {
  const dir = mkdtempSync(join(tmpdir(), 'convplan-'))
  try {
    const coldrift = join(dir, 'column_drift_report.json')
    const verify = join(dir, 'verification_report.json')
    const out = join(dir, 'plan.json')
    writeFileSync(coldrift, JSON.stringify(report))
    writeFileSync(
      verify,
      JSON.stringify({
        target: 'https://live.supabase.co',
        summary: { checked: 1, ok: 1, missing: 0, drift: 0 },
        missing: [],
        drift: [],
      }),
    )
    const stdout = execFileSync('python3', ['scripts/plan_migration_convergence.py'], {
      cwd: ROOT,
      encoding: 'utf8',
      env: {
        ...process.env,
        CONV_COLDRIFT: coldrift,
        CONV_VERIFY: verify,
        CONV_OUT: out,
      },
    })
    return { stdout, status: 0 }
  } catch (e) {
    const err = e as { status?: number; stdout?: string; stderr?: string }
    return { stdout: `${err.stdout ?? ''}${err.stderr ?? ''}`, status: err.status ?? 1 }
  } finally {
    rmSync(dir, { recursive: true, force: true })
  }
}

describe('convergence planner handles column drift classes', () => {
  it('does not crash when a drifted column has no defining migration', () => {
    const { status, stdout } = runPlanner({
      target: 'https://live.supabase.co',
      summary: { probed: 1, ok: 0, drift: 1, unknown: 0 },
      column_drift: [
        {
          table: 'invoices',
          column: 'contact_id',
          defined_in: null,
          kind: 'SCHEMA_DEFECT',
        },
      ],
    })
    expect(stdout).not.toContain('TypeError')
    expect(stdout).not.toContain('NoneType')
    // It must not be swallowed into a silent empty plan either.
    expect(status).toBe(1)
  })

  it('reports a schema defect as an unrepairable plan item, never silently', () => {
    const { status, stdout } = runPlanner({
      target: 'https://live.supabase.co',
      summary: { probed: 2, ok: 0, drift: 2, unknown: 0 },
      column_drift: [
        { table: 'invoices', column: 'contact_id', defined_in: null, kind: 'SCHEMA_DEFECT' },
        {
          table: 'business_branding',
          column: 'address',
          defined_in: '012_custom_branding.sql',
          kind: 'DEPLOYMENT_DRIFT',
        },
      ],
    })
    expect(status).toBe(0)
    expect(stdout).toContain('SCHEMA_DEFECT')
    expect(stdout).toContain('invoices.contact_id')
    expect(stdout).toContain('CODE_FIX_REQUIRED')
    // The deployment-drift table still converges.
    expect(stdout).toContain('business_branding')
  })

  it('keeps the real production drift report working end to end', () => {
    // The committed report is a placeholder, so drive the planner from the
    // real shape: 6 tables, all DEPLOYMENT_DRIFT with a defining migration.
    const real = {
      target: 'https://live.supabase.co',
      summary: { probed: 16, ok: 0, drift: 16, unknown: 0 },
      column_drift: [
        { table: 'activity_timeline', column: 'entity_type', defined_in: '038_critical_infrastructure.sql' },
        { table: 'business_branding', column: 'address', defined_in: '012_custom_branding.sql' },
        { table: 'cost_centers', column: 'name', defined_in: '031_business_infrastructure.sql' },
      ],
    }
    const { status, stdout } = runPlanner(real)
    expect(status).toBe(0)
    expect(stdout).toContain('column_tables=3')
    expect(stdout).toContain('schema_defects=0')
  })
})

describe('the planner source keeps the null guard', () => {
  it('handles a null defined_in without an arithmetic fallback', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/plan_migration_convergence.py'), 'utf8')
    // The bug: `c["defined_in"]` used unguarded as a path component.
    expect(src).toMatch(/src = c\.get\("defined_in"\)/)
    // The lazy non-fix must not be present: it would drop the finding.
    expect(src).not.toMatch(/defined_in"\]\s*or\s*""/)
    // The class must be surfaced, not skipped.
    expect(src).toContain('SCHEMA_DEFECT')
    expect(src).toContain('CODE_FIX_REQUIRED')
  })
})
