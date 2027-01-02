// ============================================
// AUTH SECURITY — rate limiting + security-event logging
// ============================================
// The canonical client for the pre-auth security RPCs.
// Protocol:
//   1. Before an auth attempt:  checkAuthRateLimit  (read-only — never counts)
//   2. After a FAILED attempt:  recordAuthFailure    (counts + may lock out)
//   3. After a SUCCESS:         resetAuthRateLimit   (clears past failures)
//   4. Always:                  logSecurityEvent     (best-effort audit)
//
// Availability: rate-limit checks FAIL CLOSED. If the RPC is unavailable,
// malformed, or returns an unusable response, authentication is denied rather
// than silently bypassing the security control. Audit logging and successful
// login cleanup remain best-effort and do not block a valid login.

import { supabase } from './supabase'

export interface RateLimitVerdict {
  allowed: boolean
  attempts: number
  retryAfterSeconds: number
}

export interface RateLimitOptions {
  maxAttempts: number
  windowSeconds: number
  lockoutSeconds: number
}

const FAIL_CLOSED: RateLimitVerdict = { allowed: false, attempts: 0, retryAfterSeconds: 60 }

// PostgREST returns set-returning (TABLE) RPCs as an ARRAY of rows.
export function normalizeRateLimitRows(data: unknown): RateLimitVerdict | null {
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') return null
  const r = row as Record<string, unknown>
  if (typeof r.allowed !== 'boolean') return null
  return {
    allowed: r.allowed,
    attempts: typeof r.attempts === 'number' ? r.attempts : 0,
    retryAfterSeconds: typeof r.retry_after === 'number' ? r.retry_after : 0,
  }
}

function warnUnavailable(name: string, error: unknown) {
  console.warn(`[authSecurity] ${name} unavailable; authentication is blocked:`, error)
}

export async function checkAuthRateLimit(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
  opts: RateLimitOptions,
): Promise<RateLimitVerdict> {
  try {
    const { data, error } = await supabase.rpc('check_auth_rate_limit', {
      p_identifier: identifier,
      p_action: action,
      p_max_attempts: opts.maxAttempts,
      p_window_seconds: opts.windowSeconds,
      p_lockout_seconds: opts.lockoutSeconds,
    })
    if (error) {
      warnUnavailable('check_auth_rate_limit', error.message)
      return FAIL_CLOSED
    }
    return normalizeRateLimitRows(data) ?? FAIL_CLOSED
  } catch (err) {
    warnUnavailable('check_auth_rate_limit', err)
    return FAIL_CLOSED
  }
}

export async function recordAuthFailure(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
  opts: RateLimitOptions,
): Promise<RateLimitVerdict> {
  try {
    const { data, error } = await supabase.rpc('record_auth_failure', {
      p_identifier: identifier,
      p_action: action,
      p_max_attempts: opts.maxAttempts,
      p_window_seconds: opts.windowSeconds,
      p_lockout_seconds: opts.lockoutSeconds,
    })
    if (error) {
      warnUnavailable('record_auth_failure', error.message)
      return FAIL_CLOSED
    }
    return normalizeRateLimitRows(data) ?? FAIL_CLOSED
  } catch (err) {
    warnUnavailable('record_auth_failure', err)
    return FAIL_CLOSED
  }
}

export async function resetAuthRateLimit(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
): Promise<void> {
  try {
    await supabase.rpc('reset_auth_rate_limit', { p_identifier: identifier, p_action: action })
  } catch {
    // Best-effort cleanup after a successful authentication.
  }
}

export function logSecurityEvent(
  eventType: string,
  email: string | null,
  success: boolean,
  metadata: Record<string, unknown> = {},
): void {
  supabase
    .rpc('log_security_event', {
      p_event_type: eventType,
      p_email: email,
      p_metadata: metadata,
      p_success: success,
    })
    .then(() => {}, () => {})
}

export function rateLimitMessage(verdict: RateLimitVerdict, noun: string): string {
  const mins = Math.max(1, Math.ceil(verdict.retryAfterSeconds / 60))
  return `Too many ${noun} attempts. Try again in ${mins} minute${mins === 1 ? '' : 's'}.`
}
