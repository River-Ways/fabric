import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import {
  normalizeAuthGuardBody,
  authGuardMessage,
  checkAuthGuard,
  resetAuthGuard,
} from '../../../src/lib/authGuard'

// The pre-auth guard is the application-owned brute-force control. Its
// contract matters in three ways:
//   1. it must never turn a guard outage into a lockout (fail OPEN);
//   2. it must never be keyable on an email, or it becomes an account-lockout
//      DoS — the exact reason the previous helpers were revoked;
//   3. a denial must be honoured with a usable retry message.

describe('normalizeAuthGuardBody', () => {
  it('accepts an allow verdict', () => {
    expect(normalizeAuthGuardBody({ allowed: true, retry_after: 0 })).toEqual({
      allowed: true, retryAfterSeconds: 0, degraded: false,
    })
  })

  it('accepts a denial verdict with retry timing', () => {
    expect(normalizeAuthGuardBody({ allowed: false, retry_after: 900 })).toEqual({
      allowed: false, retryAfterSeconds: 900, degraded: false,
    })
  })

  it('treats a missing allowed flag as degraded, never as a denial', () => {
    // A malformed body must not lock a user out.
    for (const body of [{}, null, undefined, 'nope', { allowed: 'yes' }]) {
      const verdict = normalizeAuthGuardBody(body)
      expect(verdict.allowed).toBe(true)
      expect(verdict.degraded).toBe(true)
    }
  })

  it('defaults retry_after to 0 when absent or non-numeric', () => {
    expect(normalizeAuthGuardBody({ allowed: false }).retryAfterSeconds).toBe(0)
    expect(normalizeAuthGuardBody({ allowed: false, retry_after: 'x' }).retryAfterSeconds).toBe(0)
  })
})

describe('authGuardMessage', () => {
  it('rounds up to whole minutes and pluralises correctly', () => {
    expect(authGuardMessage({ allowed: false, retryAfterSeconds: 30, degraded: false }))
      .toBe('Too many sign-in attempts. Try again in 1 minute.')
    expect(authGuardMessage({ allowed: false, retryAfterSeconds: 900, degraded: false }))
      .toBe('Too many sign-in attempts. Try again in 15 minutes.')
  })

  it('never says zero minutes', () => {
    expect(authGuardMessage({ allowed: false, retryAfterSeconds: 0, degraded: false }))
      .toContain('1 minute')
  })

  it('accepts a custom noun', () => {
    expect(authGuardMessage({ allowed: false, retryAfterSeconds: 60, degraded: false }, 'signup'))
      .toBe('Too many signup attempts. Try again in 1 minute.')
  })
})

describe('checkAuthGuard fail-open behaviour', () => {
  const originalFetch = global.fetch
  beforeEach(() => {
    vi.restoreAllMocks()
    // Without a Supabase URL the guard short-circuits to DEGRADED before it
    // ever reaches fetch, so the transport behaviour cannot be exercised.
    vi.stubEnv('VITE_SUPABASE_URL', 'https://project.test.supabase.co')
    vi.stubEnv('VITE_SUPABASE_ANON_KEY', 'test-anon-key')
  })
  afterEach(() => {
    global.fetch = originalFetch
    vi.unstubAllEnvs()
  })

  it('allows the attempt when the network is unreachable', async () => {
    global.fetch = vi.fn().mockRejectedValue(new Error('network down')) as unknown as typeof fetch
    const verdict = await checkAuthGuard('auth_login')
    expect(verdict.allowed).toBe(true)
    expect(verdict.degraded).toBe(true)
  })

  it('allows the attempt on a 5xx from the guard', async () => {
    global.fetch = vi.fn().mockResolvedValue(
      new Response('boom', { status: 500 }),
    ) as unknown as typeof fetch
    const verdict = await checkAuthGuard('auth_login')
    expect(verdict.allowed).toBe(true)
    expect(verdict.degraded).toBe(true)
  })

  it('propagates a genuine 429 denial', async () => {
    global.fetch = vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ allowed: false, retry_after: 300 }), {
        status: 429,
        headers: { 'Content-Type': 'application/json' },
      }),
    ) as unknown as typeof fetch
    const verdict = await checkAuthGuard('auth_login')
    expect(verdict.allowed).toBe(false)
    expect(verdict.retryAfterSeconds).toBe(300)
  })

  it('never sends an email or any identifier in the request body', async () => {
    const spy = vi.fn().mockResolvedValue(
      new Response(JSON.stringify({ allowed: true }), { status: 200 }),
    )
    global.fetch = spy as unknown as typeof fetch
    await checkAuthGuard('auth_login')
    const body = JSON.parse((spy.mock.calls[0][1] as RequestInit).body as string)
    expect(Object.keys(body).sort()).toEqual(['action', 'mode'])
    expect(JSON.stringify(body)).not.toMatch(/@/)
  })

  it('reset is best-effort and never throws', async () => {
    global.fetch = vi.fn().mockRejectedValue(new Error('down')) as unknown as typeof fetch
    await expect(resetAuthGuard('auth_login')).resolves.toBeUndefined()
  })
})
