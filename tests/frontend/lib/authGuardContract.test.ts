import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

// Pre-auth guard contract: the edge function and the migration must agree.
//
// WHY THIS EXISTS
// The guard is inert until it is deployed (see the reliability report P0-5/P0-6),
// so nothing in production currently exercises the edge-to-database contract.
// A mismatch would therefore not surface until activation, at which point the
// limiter would either error or silently no-op. These assertions pin the
// contract so activation cannot fail on a name or arity drift.
//
// This is a static contract check, not a behavioural one. The behaviour is
// proven in tests/database/46_auth_bruteforce_guard.sql (semantics) and
// tests/database/48_rate_limiter_concurrency.sql (atomicity).

const ROOT = resolve(__dirname, '../../..')
const MIGRATION = resolve(
  ROOT,
  'supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzz_auth_login_bruteforce_guard.sql',
)
const EDGE = resolve(ROOT, 'supabase/functions/auth-guard/index.ts')

const rawMigration = readFileSync(MIGRATION, 'utf8')
const rawEdge = readFileSync(EDGE, 'utf8')

/**
 * Strip comments before asserting on code.
 *
 * These files explain WHY email-keying was rejected, so the word "email"
 * appears in prose. An assertion about code must not be satisfied or tripped by
 * a comment, or it tests the documentation instead of the behaviour.
 */
function stripSqlComments(src: string): string {
  return src.replace(/--[^\n]*/g, '')
}
function stripTsComments(src: string): string {
  return src.replace(/\/\/[^\n]*/g, '').replace(/\/\*[\s\S]*?\*\//g, '')
}

const migration = rawMigration
const migrationCode = stripSqlComments(rawMigration)
const edge = rawEdge
const edgeCode = stripTsComments(rawEdge)

/** The parameter names the edge function actually sends. */
function edgeRpcParams(): string[] {
  const call = edge.slice(edge.indexOf('.rpc("consume_auth_attempt_limit"'))
  const body = call.slice(0, call.indexOf('})'))
  return [...body.matchAll(/\b(p_[a-z_]+)\s*:/g)].map((m) => m[1]).sort()
}

describe('pre-auth guard contract', () => {
  it('the edge function calls the RPC the migration defines', () => {
    expect(migration).toContain('FUNCTION public.consume_auth_attempt_limit(')
    expect(edge).toContain('consume_auth_attempt_limit')
  })

  it('every parameter the edge sends exists in the migration signature', () => {
    const sig = migration.slice(
      migration.indexOf('FUNCTION public.consume_auth_attempt_limit('),
    )
    const signature = sig.slice(0, sig.indexOf(')'))
    const sent = edgeRpcParams()
    expect(sent.length).toBeGreaterThan(0)
    for (const param of sent) {
      expect(signature, `edge sends ${param} but the migration does not declare it`).toContain(
        param,
      )
    }
  })

  it('the edge sends exactly the five declared parameters', () => {
    expect(edgeRpcParams()).toEqual([
      'p_action',
      'p_identifier',
      'p_lockout_seconds',
      'p_max_attempts',
      'p_window_seconds',
    ])
  })

  it('the action allowlists agree exactly', () => {
    // The migration refuses any action outside its IN (...) list; the edge
    // refuses any action outside ALLOWED_ACTIONS. If they diverge, one layer
    // permits what the other rejects, and the guard either 400s or no-ops.
    // Read the two declarations specifically — a bare quoted-token scan also
    // matches the table name auth_rate_limits.
    const edgeSet = edgeCode.slice(edgeCode.indexOf('ALLOWED_ACTIONS'))
    const edgeActions = [
      ...edgeSet.slice(0, edgeSet.indexOf(']')).matchAll(/"(auth_[a-z_]+)"/g),
    ]
      .map((m) => m[1])
      .sort()

    const migSet = migrationCode.slice(migrationCode.indexOf('v_action NOT IN'))
    const migActions = [
      ...migSet.slice(0, migSet.indexOf(')')).matchAll(/'(auth_[a-z_]+)'/g),
    ]
      .map((m) => m[1])
      .sort()

    expect(edgeActions).toEqual(['auth_login', 'auth_password_reset', 'auth_signup'])
    expect(migActions).toEqual(edgeActions)
  })

  it('the limiter is service-role only and unreachable from a browser', () => {
    expect(migration).toMatch(
      /REVOKE ALL ON FUNCTION public\.consume_auth_attempt_limit[\s\S]{0,120}FROM PUBLIC, anon, authenticated/,
    )
    expect(migration).toMatch(
      /GRANT EXECUTE ON FUNCTION public\.consume_auth_attempt_limit[\s\S]{0,120}TO service_role/,
    )
  })

  it('thresholds are clamped server-side so a caller cannot widen them', () => {
    expect(migration).toContain('LEAST(GREATEST(COALESCE(p_max_attempts')
    expect(migration).toContain('LEAST(GREATEST(COALESCE(p_window_seconds')
    expect(migration).toContain('LEAST(GREATEST(COALESCE(p_lockout_seconds')
  })

  it('the key is never derived from a caller-supplied email', () => {
    // The whole point of replacing the email-keyed helpers. The RPC must not
    // read an email, and the edge must not pass one.
    expect(edgeCode).not.toMatch(/p_identifier:\s*[^,\n]*email/i)
    expect(migrationCode).not.toMatch(/email/i)
  })

  it('the fingerprint namespace is stable so existing counters keep matching', () => {
    expect(edge).toContain('avenize:auth-guard-v1:')
  })

  it('the identifier the edge writes matches the shape the migration accepts', () => {
    expect(edge).toContain('"auth-ip-v1:" + fingerprint')
    // The migration truncates at 255; the prefix plus a 64-char digest is well
    // inside that, so a real key is never silently truncated into a collision.
    expect('auth-ip-v1:'.length + 64).toBeLessThan(255)
  })

  it('the REVOKEs are existence-guarded so the file cannot abort mid-way', () => {
    // A bare REVOKE on a missing function raises 42883 and aborts the rest of
    // the file, which would silently skip the PII purge.
    expect(migration).toContain('to_regprocedure')
    expect(migration).toMatch(/IF to_regprocedure\(v_sig\) IS NOT NULL THEN/)
  })

  it('fail-open on an unavailable limiter is explicit, not accidental', () => {
    // Deliberate: a limiter outage must not lock every user out of login.
    // Asserted here so the choice is visible and cannot be flipped silently.
    expect(edge).toMatch(/auth-guard limiter unavailable[\s\S]{0,120}degraded: true/)
  })
})
