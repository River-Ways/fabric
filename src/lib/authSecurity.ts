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

const FAIL_CLOSED: RateLimitVerdict = { allowed: false, attempts: -1, retryAfterSeconds: 60 }

// PostgREST returns set-returning (TABLE) RPCs as an ARRAY of rows.
export function normalizeRateLimitRows(data: unknown): RateLimitVerdict | null {
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') return null
  const r = row as Record<string, unknown>
  if (typeof r.allowed !== 'boolean') return null
  return {
    allowed: r.allowed,
    attempts: typeof r.attempts === 'number' ? r.attempts : 0,
    retryAfterSeconds: typeof r.retryAfterSeconds === 'number' ? r.retryAfterSeconds : typeof r.retry_after === 'number' ? r.retry_after : 0,
  }
}

function warnUnavailable(name: string, error: unknown) {
  console.warn(`[authSecurity] ${name} unavailable; authentication is blocked:`, error)
}

async function callTrustedRateLimiter(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
  operation: 'check' | 'attempt' | 'failure' | 'success',
): Promise<RateLimitVerdict> {
  try {
    const { data, error } = await supabase.functions.invoke('auth-rate-limit', {
      body: { email: identifier.trim().toLowerCase(), action, operation },
    })
    if (error) {
      warnUnavailable('auth-rate-limit edge function', error.message)
      return FAIL_CLOSED
    }
    const verdict = normalizeRateLimitRows(data)
    if (!verdict) {
      warnUnavailable('auth-rate-limit edge function', 'malformed response')
      return FAIL_CLOSED
    }
    return verdict
  } catch (err) {
    warnUnavailable('auth-rate-limit edge function', err)
    return FAIL_CLOSED
  }
}

export async function checkAuthRateLimit(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
  _opts: RateLimitOptions,
): Promise<RateLimitVerdict> {
  return callTrustedRateLimiter(identifier, action, 'check')
}

export async function consumeAuthRateLimit(
  identifier: string,
  action: 'signup' | 'password_reset',
  _opts: RateLimitOptions,
): Promise<RateLimitVerdict> {
  return callTrustedRateLimiter(identifier, action, 'attempt')
}

export async function recordAuthFailure(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
  _opts: RateLimitOptions,
): Promise<RateLimitVerdict> {
  return callTrustedRateLimiter(identifier, action, 'failure')
}

export async function resetAuthRateLimit(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
): Promise<void> {
  const verdict = await callTrustedRateLimiter(identifier, action, 'success')
  if (!verdict.allowed) warnUnavailable('auth-rate-limit reset', 'unable to clear successful authentication bucket')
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
  if (verdict.attempts < 0) return `We can't verify ${noun} security right now. Please try again in about a minute.`
  const mins = Math.max(1, Math.ceil(verdict.retryAfterSeconds / 60))
  return `Too many ${noun} attempts. Try again in ${mins} minute${mins === 1 ? '' : 's'}.`
}
