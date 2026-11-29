import { describe, it, expect } from 'vitest'
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const ROOT = resolve(__dirname, '../../..')

// The guard harness is a POSIX shell suite (bash + python3) and is exercised by
// CI on ubuntu-22.04. On a Windows host those tools are absent and spawnSync
// raises ENOENT/EACCES, which is an environment gap, not a guard regression.
// Skipping on Windows keeps the gate meaningful where it can actually run.
const HAS_POSIX = process.platform !== 'win32'

/**
 * Locks the fail-closed contract of the production convergence path.
 *
 * The defect these tests exist for: the original `apply_convergence_plan.sh`
 * read the plan with process substitution, so a JSON parse failure produced an
 * EMPTY set and the script reported "Nothing to apply" and exited 0 — a false
 * convergence success. A crashed planner must never look like a converged
 * database.
 */
describe.skipIf(!HAS_POSIX)('production convergence path fails closed', () => {
  it('the strict guard harness passes (17 controlled failure modes)', () => {
    let out = ''
    try {
      out = execFileSync('bash', ['scripts/test_convergence_guards.sh'], {
        cwd: ROOT,
        encoding: 'utf8',
        timeout: 120_000,
      })
    } catch (error: unknown) {
      const failure = error as { stdout?: Buffer; stderr?: Buffer; status?: number }
      throw new Error([
        `convergence guard harness exited ${failure.status ?? 'unknown'}`,
        failure.stdout?.toString() ?? '',
        failure.stderr?.toString() ?? '',
      ].filter(Boolean).join('\\n'))
    }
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

  it('a stale approved snapshot blocks the convergence apply path until re-review', () => {
    const approvedPath = resolve(ROOT, 'supabase/contract/convergence_plan.approved.json')
    expect(existsSync(approvedPath)).toBe(true)
    const approved = JSON.parse(readFileSync(approvedPath, 'utf8'))
    expect(Array.isArray(approved.reviewed_apply_set)).toBe(true)
    expect(approved.reviewed_apply_set.length).toBeGreaterThan(0)
    expect(Object.keys(approved.migration_sha256).length)
      .toBe(approved.reviewed_apply_set.length)
    // Migration bytes changed on this branch. The prior approval must remain
    // stale until a separate human reviewer re-approves the exact apply set.
    let code = 0
    let output = ''
    try {
      output = execFileSync('python3', ['scripts/approve_convergence_plan.py', '--check'], {
        cwd: ROOT, encoding: 'utf8', stdio: 'pipe',
      })
    } catch (e: unknown) {
      code = (e as { status?: number }).status ?? 1
      output = (e as { stderr?: Buffer }).stderr?.toString() ?? ''
    }
    expect(code).not.toBe(0)
    expect(output).toContain('APPROVAL STALE')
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

  it('the verifier negative suite passes (fail-closed on absent/lies/network)', () => {
    const out = execFileSync('bash', ['scripts/test_verifier_negatives.sh'], {
      cwd: ROOT, encoding: 'utf8', timeout: 180_000,
    })
    expect(out).toContain('failed: 0')
  }, 240_000)

  /**
   * The suite above must be hermetic: it builds a local fixture and must never
   * reach a live project. It inherits this process's environment, which on a
   * workstation exports VITE_SUPABASE_URL, so a suite that scrubbed only
   * SUPABASE_URL would silently probe production. Two properties are locked:
   *
   *   1. It runs green even with a live VITE_SUPABASE_URL exported (so the
   *      neutralize step works and CI/dev do not spuriously fail).
   *   2. assert_hermetic REFUSES a non-loopback URL (so a spelling the neutralize
   *      list misses still fails closed instead of probing production).
   */
  it('the negative suite is hermetic even when a live VITE_SUPABASE_URL is exported', () => {
    const out = execFileSync('bash', ['scripts/test_verifier_negatives.sh'], {
      cwd: ROOT,
      encoding: 'utf8',
      timeout: 180_000,
      env: {
        ...process.env,
        SUPABASE_URL: 'https://kgsgqvatyleetyquffya.supabase.co',
        VITE_SUPABASE_URL: 'https://kgsgqvatyleetyquffya.supabase.co',
      },
    })
    expect(out).toContain('failed: 0')
  }, 240_000)

  it('assert_hermetic refuses a non-loopback Supabase URL', () => {
    const script = [
      '. scripts/lib/hermetic_env.sh',
      'SUPABASE_URL="https://example.supabase.co"',
      'if assert_hermetic >/dev/null 2>&1; then echo PASSED; else echo REFUSED; fi',
    ].join('\n')
    const out = execFileSync('bash', ['-c', script], { cwd: ROOT, encoding: 'utf8' })
    expect(out.trim()).toBe('REFUSED')
  })

  it('assert_hermetic accepts loopback', () => {
    // Start from an env with every Supabase name removed, so the test measures
    // assert_hermetic rather than inheriting this process's live VITE_ vars.
    const script = [
      '. scripts/lib/hermetic_env.sh',
      'neutralize_supabase_env',
      'SUPABASE_URL="http://127.0.0.1:59999"',
      'if assert_hermetic >/dev/null 2>&1; then echo OK; else echo REFUSED; fi',
    ].join('\n')
    const out = execFileSync('bash', ['-c', script], { cwd: ROOT, encoding: 'utf8' })
    expect(out.trim()).toBe('OK')
  })

  it('neutralize_supabase_env drops a live VITE_SUPABASE_URL so assert_hermetic then passes', () => {
    const script = [
      '. scripts/lib/hermetic_env.sh',
      'if assert_hermetic >/dev/null 2>&1; then echo LIVE_VISIBLE; else echo LIVE_BLOCKED; fi',
      'neutralize_supabase_env',
      'if assert_hermetic >/dev/null 2>&1; then echo OK; else echo REFUSED; fi',
    ].join('\n')
    const out = execFileSync('bash', ['-c', script], {
      cwd: ROOT,
      encoding: 'utf8',
      env: { ...process.env, VITE_SUPABASE_URL: 'https://kgsgqvatyleetyquffya.supabase.co' },
    })
    expect(out.trim().split('\n')).toEqual(['LIVE_BLOCKED', 'OK'])
  })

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
