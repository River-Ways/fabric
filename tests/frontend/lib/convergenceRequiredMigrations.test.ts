import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')

/**
 * Locks the contract that the drift-invisible security closures (C1/M-1, C2/M-2)
 * cannot be omitted from the reviewed production convergence set.
 *
 * The defect this exists for: the convergence planner derives its migration set
 * from the drift reports (missing objects, signature drift, column drift). The
 * C2 closure re-declares 20 SECURITY DEFINER RPCs that ALREADY EXIST in
 * production under an insecure definition, so the object probe sees them
 * present and the signature probe sees no drift — no report mentions them and
 * the planner omitted the migration entirely. The production security fix would
 * have been applied silently without it.
 */
const REQUIRED = [
  'zzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_surface_lockdown.sql',
  'zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql',
]

describe('convergence plan cannot omit the required security migrations', () => {
  it('the requirements module names both closures', () => {
    const mod = readFileSync(resolve(ROOT, 'scripts/convergence_requirements.py'), 'utf8')
    for (const m of REQUIRED) expect(mod).toContain(m)
  })

  it('the committed plan includes both, and sorts them last', () => {
    const plan = JSON.parse(
      readFileSync(resolve(ROOT, 'supabase/contract/convergence_plan.json'), 'utf8'),
    )
    for (const m of REQUIRED) expect(plan.reviewed_apply_set).toContain(m)
    // They must sort after every canonical timestamp (dependency order).
    expect(plan.reviewed_apply_set.slice(-2).sort()).toEqual([...REQUIRED].sort())
    expect(plan.required_security_migration_set.sort()).toEqual([...REQUIRED].sort())
  })

  it('the approved snapshot pins both, with hashes', () => {
    const approved = JSON.parse(
      readFileSync(resolve(ROOT, 'supabase/contract/convergence_plan.approved.json'), 'utf8'),
    )
    for (const m of REQUIRED) {
      expect(approved.reviewed_apply_set).toContain(m)
      expect(approved.migration_sha256[m]).toMatch(/^[0-9a-f]{64}$/)
    }
  })

  it('the validator accepts the committed pair', () => {
    const out = execFileSync('python3', ['scripts/validate_convergence_plan.py'], {
      cwd: ROOT, encoding: 'utf8', timeout: 60_000,
    })
    for (const m of REQUIRED) expect(out).toContain(m)
  })

  it('the guard harness proves exit 11 and 12 (24/24)', () => {
    const out = execFileSync('bash', ['scripts/test_convergence_guards.sh'], {
      cwd: ROOT, encoding: 'utf8', timeout: 120_000,
    })
    expect(out).toContain('failed: 0')
    expect(out).toContain('required migration dropped from the plan (exit 11)')
    expect(out).toContain('required migration dropped from the approved snapshot (exit 12)')
  }, 180_000)

  it('every closure RPC is guarded', () => {
    const out = execFileSync('python3', ['scripts/verify_redteam_closure.py'], {
      cwd: ROOT, encoding: 'utf8', timeout: 60_000,
    })
    expect(out).toContain('PASS')
    expect(out).toMatch(/guarded RPCs: 18\/18/)
  })
})
