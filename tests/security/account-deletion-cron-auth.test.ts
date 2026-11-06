import { describe, expect, it } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve } from 'node:path'

const read = (p: string) => readFileSync(resolve(process.cwd(), p), 'utf8')
const readDir = (p: string) => readdirSync(resolve(process.cwd(), p))

/**
 * The account-deletion scheduler previously sent a raw shared secret as
 * `Authorization: Bearer <secret>` to a function deployed with --no-verify-jwt.
 * That is not a valid JWT, so every invocation was rejected with 401 and account
 * deletions never ran. These assertions pin the corrected contract.
 */
describe('account-deletion scheduler authentication', () => {
  const fn = read('supabase/functions/process-account-deletions/index.ts')
  const migration = read(
    'supabase/migrations/20261022090000_account_deletion_scheduler_auth_repair.sql',
  )
  // The RPC lives in a file that sorts after 998's blanket GRANT, because that
  // blanket grant would otherwise reverse the client EXECUTE revoke.
  const closure = read(
    'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql',
  )

  it('authenticates through the x-cron-secret header validated against Vault', () => {
    expect(fn).toContain('x-cron-secret')
    expect(fn).toContain('account_deletion_cron_authorized')
  })

  it('never treats the service-role key or a bearer token as the scheduler secret', () => {
    // The old check compared an Authorization header to `Bearer ${serviceKey}`.
    expect(fn).not.toMatch(/headers\.get\(\s*["']authorization["']\s*\)/)
    expect(fn).not.toMatch(/Bearer \$\{serviceKey\}/)
    // A rejected caller must fail closed before any deletion work runs.
    expect(fn).toMatch(/status:401/)
  })

  it('keeps the deletion work behind the authorization check', () => {
    const authIndex = fn.indexOf('account_deletion_cron_authorized')
    const claimIndex = fn.indexOf('claim_account_deletion_requests')
    const deleteIndex = fn.indexOf('deleteUser')
    expect(authIndex).toBeGreaterThan(-1)
    expect(claimIndex).toBeGreaterThan(authIndex)
    expect(deleteIndex).toBeGreaterThan(claimIndex)
  })

  it('schedules the job with the dedicated header and no Authorization header', () => {
    expect(migration).toContain('x-cron-secret')
    expect(migration).not.toMatch(/'Authorization'/)
    expect(migration).toContain('account_deletion_cron_secret_v2')
  })

  it('keeps the Vault-backed authorization RPC service-role only', () => {
    // REVOKE ... FROM PUBLIC does NOT remove a grant made directly to a role, and
    // 998_create_all_missing_tables.sql grants EXECUTE to `authenticated` explicitly.
    // A PUBLIC-only revoke therefore leaves the secret oracle client-executable on
    // replay (measured: authenticated=true on pass B, false on pass A), so the client
    // roles must be named explicitly.
    expect(closure).toMatch(
      /REVOKE ALL ON FUNCTION public\.account_deletion_cron_authorized\(text\)\s+FROM PUBLIC, anon, authenticated/,
    )
    expect(closure).not.toMatch(
      /REVOKE ALL ON FUNCTION public\.account_deletion_cron_authorized\(text\) FROM PUBLIC;/,
    )
    expect(closure).toContain('GRANT EXECUTE ON FUNCTION public.account_deletion_cron_authorized(text) TO service_role')
    // The closure must also re-assert the revoke for the sibling cron RPC, which
    // 998's blanket grant leaves client-executable on a fresh replay.
    expect(closure).toContain('paystack_reconcile_cron_authorized')
    expect(closure).toMatch(/REVOKE EXECUTE ON FUNCTION public\.paystack_reconcile_cron_authorized\(text\) FROM PUBLIC, anon, authenticated/)
    // And it must fail loudly if the ordering is ever broken: negative controls for
    // every client role plus a positive control for the trusted principal.
    expect(closure).toContain('has_function_privilege')
    expect(closure).toContain('RAISE EXCEPTION')
    expect(closure).toMatch(/anon can execute account_deletion_cron_authorized/)
    expect(closure).toMatch(/service_role cannot execute account_deletion_cron_authorized/)
  })

  it('places the authorization RPC after the 998 blanket grant', () => {
    const order = readDir('supabase/migrations').sort()
    const blanket = order.findIndex((f) => f.includes('reconcile_998_blanket_function_grant'))
    const closureIdx = order.findIndex((f) => f.includes('account_deletion_cron_auth_rpc_closure'))
    expect(blanket).toBeGreaterThan(-1)
    expect(closureIdx).toBeGreaterThan(blanket)
  })

  it('never commits the secret value', () => {
    // Only the Vault secret NAME may appear; a literal assignment would leak it.
    expect(migration).not.toMatch(/account_deletion_cron_secret_v2'\s*,\s*'[0-9a-f]{32,}/)
    expect(migration).toContain('gen_random_bytes(32)')
  })
})
