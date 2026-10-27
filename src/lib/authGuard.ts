// Shared client for the pre-auth brute-force guard.
//
// Login, signup and password reset run BEFORE a session exists, so they cannot
// call the limiter RPC directly (it is service_role-only by design — see
// zzzzzzzzzzzzzz_auth_rate_limit_rpc_lockdown.sql). They call the `auth-guard`
// edge function instead, which holds the service role and derives the key from
// the trusted client IP.
//
// Key properties this module preserves:
//   * the key is never an email, so it cannot be used to lock out a chosen account;
//   * failure to reach the guard FAILS OPEN for the check (a guard outage must
//     not lock every user out of their own account) — the opposite of the
//     expensive-endpoint limiters, and deliberately so;
//   * nothing sensitive is ever logged.

export type AuthGuardAction = 'auth_login' | 'auth_signup' | 'auth_password_reset'

export interface AuthGuardVerdict {
  allowed: boolean
  retryAfterSeconds: number
  /** True when the guard could not be reached and the caller proceeded anyway. */
  degraded: boolean
}

const ALLOW: AuthGuardVerdict = { allowed: true, retryAfterSeconds: 0, degraded: false }
const DEGRADED: AuthGuardVerdict = { allowed: true, retryAfterSeconds: 0, degraded: true }

/** Normalize the guard's JSON body. Exported for testing. */
export function normalizeAuthGuardBody(data: unknown): AuthGuardVerdict {
  if (!data || typeof data !== 'object') return DEGRADED
  const d = data as Record<string, unknown>
  if (typeof d.allowed !== 'boolean') return DEGRADED
  return {
    allowed: d.allowed,
    retryAfterSeconds: typeof d.retry_after === 'number' ? d.retry_after : 0,
    degraded: false,
  }
}

function guardUrl(): string | null {
  const base = import.meta.env?.VITE_SUPABASE_URL as string | undefined
  if (!base) return null
  return `${base.replace(/\/+$/, '')}/functions/v1/auth-guard`
}

function anonKey(): string | null {
  return (import.meta.env?.VITE_SUPABASE_ANON_KEY as string | undefined) ?? null
}

/**
 * Ask the guard whether this attempt may proceed.
 *
 * Fails OPEN: if the guard is unreachable the user proceeds. Blocking sign-in
 * because a rate limiter is down would be a self-inflicted outage, and the
 * guard is defence-in-depth behind the platform's own controls rather than the
 * only gate.
 */
export async function checkAuthGuard(action: AuthGuardAction): Promise<AuthGuardVerdict> {
  const url = guardUrl()
  const key = anonKey()
  if (!url || !key) return DEGRADED

  try {
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: key,
        Authorization: `Bearer ${key}`,
      },
      body: JSON.stringify({ action, mode: 'consume' }),
    })
    if (!res.ok && res.status !== 429) return DEGRADED
    return normalizeAuthGuardBody(await res.json())
  } catch {
    return DEGRADED
  }
}

/**
 * Clear the counter after a successful authentication.
 *
 * Best-effort: a failure here only means the user keeps their failure history,
 * which is harmless compared with blocking a legitimate session.
 */
export async function resetAuthGuard(action: AuthGuardAction): Promise<void> {
  const url = guardUrl()
  const key = anonKey()
  if (!url || !key) return
  try {
    await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: key,
        Authorization: `Bearer ${key}`,
      },
      body: JSON.stringify({ action, mode: 'reset' }),
    })
  } catch {
    // best-effort
  }
}

/** Human-readable lockout message. Mirrors rateLimitMessage in authSecurity.ts. */
export function authGuardMessage(verdict: AuthGuardVerdict, noun = 'sign-in'): string {
  const mins = Math.max(1, Math.ceil(verdict.retryAfterSeconds / 60))
  return `Too many ${noun} attempts. Try again in ${mins} minute${mins === 1 ? '' : 's'}.`
}

export const AUTH_GUARD_ALLOW = ALLOW
