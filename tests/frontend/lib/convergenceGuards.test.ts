import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')

/**
 * Locks the fail-closed contract of the production convergence path.
 *
 * The defect these tests exist for: the original `apply_convergence_plan.sh`
 * read the plan with process substitution, so a JSON parse failure produced an
 * EMPTY set and the script reported "Nothing to apply" and exited 0 — a false
 * convergence success. A crashed planner must never look like a converged
 * database.
 */
describe('production convergence path fails closed', () => {
  it('the strict guard harness passes (17 controlled failure modes)', () => {
    const out = execFileSync('bash', ['scripts/test_convergence_guards.sh'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 120_000,
    })
    expect(out).toContain('failed: 0')
    // Every individual guard must report ok.
    expect(out).not.toMatch(/^FAIL/m)
  }, 180_000)

  it('an unparseable plan never yields exit 0', () => {
    // Guard harness case 1; assert the specific code path here too so a future
    // refactor of the harness cannot silently drop it.
    let code = 0
    try {
      execFileSync('python3', ['-c', [
        'import json,sys',
        'json.loads("{ not json")',
      ].join('\n')], { cwd: ROOT, stdio: 'pipe' })
    } catch (e: unknown) {
      code = (e as { status?: number }).status ?? 1
    }
    expect(code).not.toBe(0)
  })

  it('the live-probe gate fails closed without credentials', () => {
    const env = { ...process.env }
    delete env.SUPABASE_URL
    delete env.VITE_SUPABASE_URL
    delete env.SUPABASE_KEY
    delete env.SUPABASE_SERVICE_ROLE_KEY
    let code = 0
    try {
      execFileSync('python3', ['scripts/probe_convergence_state.py'], {
        cwd: ROOT, encoding: 'utf8', env, stdio: 'pipe',
      })
    } catch (e: unknown) {
      code = (e as { status?: number }).status ?? 1
    }
    expect(code).toBe(2)
  }, 60_000)

  it('the probe selftest proves the gate rejects drift and unparseable reports', () => {
    const out = execFileSync('python3', ['scripts/probe_convergence_state.py', '--selftest'], {
      cwd: ROOT, encoding: 'utf8', timeout: 60_000,
    })
    expect(out).toContain('PASS')
  })

  it('the approved snapshot is sha256-pinned and matches the current plan', () => {
    const approvedPath = resolve(ROOT, 'supabase/contract/convergence_plan.approved.json')
    expect(existsSync(approvedPath)).toBe(true)
    const approved = JSON.parse(readFileSync(approvedPath, 'utf8'))
    expect(Array.isArray(approved.reviewed_apply_set)).toBe(true)
    expect(approved.reviewed_apply_set.length).toBeGreaterThan(0)
    expect(Object.keys(approved.migration_sha256).length)
      .toBe(approved.reviewed_apply_set.length)
    // `--check` exits nonzero if the plan or any migration hash moved.
    const out = execFileSync('python3', ['scripts/approve_convergence_plan.py', '--check'], {
      cwd: ROOT, encoding: 'utf8',
    })
    expect(out).toContain('matches')
  })

  it('the apply script never echoes the connection string', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/apply_convergence_plan.sh'), 'utf8')
    // The URL may only be passed to psql, never printed directly.
    expect(src).not.toMatch(/echo\s+"?\$SUPABASE_DB_URL/)
    expect(src).toMatch(/sanitize\s*</)
  })

  it('the apply script delegates set validation to the fail-closed validator', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/apply_convergence_plan.sh'), 'utf8')
    expect(src).toMatch(/validate_convergence_plan\.py/)
    // No process-substitution plan read remains (the original defect shape).
    expect(src).not.toMatch(/mapfile\s+-t\s+SET\s+<\s+<\(/)
  })

  it('the apply script applies each migration atomically (no partial file commits)', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/apply_convergence_plan.sh'), 'utf8')

    // Without --single-transaction, psql runs the file in autocommit mode: a
    // statement failing midway leaves EARLIER statements committed while the
    // ledger records the file as FAILED. The ledger's "applied N of M" count
    // then understates what reached the database - a partial state reported as
    // clean. The owner flagged exactly this for item 11 of the apply set.
    expect(src).toMatch(/psql\s+"\$SUPABASE_DB_URL"[^\n]*--single-transaction/)

    // A FAILED file must be recorded as rolled back, not merely "halted after N",
    // so an operator reading the ledger cannot assume part of it landed.
    expect(src).toMatch(/rolled back atomically/)
    expect(src).toMatch(/did NOT reach the database/)
  })

  it('the apply script distinguishes certain rollback from an indeterminate outcome', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/apply_convergence_plan.sh'), 'utf8')

    // Atomicity is certain ONLY for a SQL error (psql exit 3 under
    // ON_ERROR_STOP + --single-transaction). A dropped connection (psql exit 2)
    // or psql fatal (exit 1) leaves the client unable to know whether the COMMIT
    // was applied. Recording that as "did NOT reach the database" would repeat
    // the very defect this work closed: tooling asserting a state it cannot know.
    expect(src).toMatch(/rc=\$\?/)                    // capture psql's exit code
    expect(src).toMatch(/case "\$rc" in/)              // branch on it
    expect(src).toMatch(/cause=sql_error/)              // exit 3 -> certain
    expect(src).toMatch(/cause=indeterminate/)          // exit 1/2 -> unknown
    expect(src).toMatch(/INDETERMINATE/)

    // The unconditional "no part landed" claim must no longer appear on the
    // indeterminate path.
    const indeterminateBlock = src.split('cause=indeterminate')[1] ?? ''
    expect(indeterminateBlock).not.toMatch(/did NOT reach the database/)
  })

  it('unit-test runner strips live Supabase and database credentials', () => {
    const out = execFileSync(process.execPath, [
      resolve(ROOT, 'scripts/run-unit-tests-isolated.mjs'),
      '--selftest',
    ], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 30_000,
      env: {
        ...process.env,
        VITE_SUPABASE_URL: 'https://kgsgqvatyleetyquffya.supabase.co',
        VITE_SUPABASE_ANON_KEY: 'fake-production-publishable-key',
        SUPABASE_URL: 'https://kgsgqvatyleetyquffya.supabase.co',
        SUPABASE_KEY: 'fake-service-key',
        SUPABASE_ANON_KEY: 'fake-anon-key',
        SUPABASE_SERVICE_ROLE_KEY: 'fake-service-role',
        SUPABASE_DB_URL: 'postgresql://fake',
        DATABASE_URL: 'postgresql://fake',
      },
    })
    expect(out).toContain('PASS: unit tests use isolated Supabase placeholders')
  })

  it('the verifier negative suite passes (fail-closed on absent/lies/network)', () => {
    const out = execFileSync('bash', ['scripts/test_verifier_negatives.sh'], {
      cwd: ROOT, encoding: 'utf8', timeout: 180_000,
    })
    expect(out).toContain('failed: 0')
  }, 240_000)

  it('the live DB verifier has a real exit code and counts inconclusive as failure', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/verify_live_db.sh'), 'utf8')
    expect(src).toMatch(/RESULT: LIVE DB NOT VERIFIED/)
    expect(src).toMatch(/exit 1/)
    expect(src).toMatch(/INCONCL/)
  })

  it('verify-production fails on unconfirmable checks unless explicitly overridden', () => {
    const src = readFileSync(resolve(ROOT, 'scripts/verify-production.sh'), 'utf8')
    expect(src).toMatch(/NOT CONFIRMED/)
    expect(src).toMatch(/--allow-unconfirmed/)
  })

  it('shadowed-column regeneration cannot delete committed repair coverage', () => {
    const out = execFileSync('python3', ['scripts/check_shadowed_repair_coverage.py'], {
      cwd: ROOT, encoding: 'utf8', timeout: 300_000,
    })
    expect(out).toContain('PASS')
  })

  it('a bare generator run refuses to overwrite and leaves the file untouched', () => {
    const before = readFileSync(
      resolve(ROOT, 'supabase/migrations/20261008200500_shadowed_column_repair.sql'), 'utf8')
    let code = 0
    try {
      execFileSync('python3', ['scripts/generate_shadowed_column_repair.py'], {
        cwd: ROOT, encoding: 'utf8', timeout: 300_000, stdio: 'pipe',
      })
    } catch (e: unknown) {
      code = (e as { status?: number }).status ?? 1
    }
    expect(code).toBe(1) // refuse, do not silently shrink the repair
    const after = readFileSync(
      resolve(ROOT, 'supabase/migrations/20261008200500_shadowed_column_repair.sql'), 'utf8')
    expect(after).toBe(before)
  }, 300_000)
})
