// ============================================
// AUTH SECURITY — rate limiting + security-event logging
// ============================================
// The canonical client for the pre-auth security RPCs
// (zzz_auth_protocol_repair.sql). One module owns this contract so production
// code never scatters raw RPC references.
//
// Protocol:
//   1. Before an auth attempt:  checkAuthRateLimit  (read-only — never counts)
//   2. After a FAILED attempt:  recordAuthFailure    (counts + may lock out)
//   3. After a SUCCESS:         resetAuthRateLimit   (clears past failures)
//   4. Always:                  logSecurityEvent     (best-effort audit)
//
// Availability: these RPCs may be absent on deployments that have not applied
// the migration. Every function FAILS OPEN for the check/reset paths (auth
// must never be blocked because security telemetry is missing). Logging
// failures emit one PII-free diagnostic per page load.
// ============================================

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

// Return a fresh verdict: consumers must not mutate later fallback results.
const failOpenVerdict = (): RateLimitVerdict => ({ allowed: true, attempts: 0, retryAfterSeconds: 0 })

// PostgREST returns set-returning (TABLE) RPCs as an ARRAY of rows. Reading
// `.allowed` off the array itself yields undefined — which a naive
// `!rl.allowed` check would treat as "denied", locking out every login. Always
// normalize through this.
export function normalizeRateLimitRows(data: unknown): RateLimitVerdict | null {
  // TABLE RPCs must return exactly one verdict; silently taking the first
  // of multiple rows could conceal a malformed security response.
  if (Array.isArray(data) && data.length !== 1) return null
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') return null
  const r = row as Record<string, unknown>
  if (typeof r.allowed !== 'boolean') return null
  return {
    allowed: r.allowed,
    attempts: typeof r.attempts === 'number' && Number.isFinite(r.attempts) && r.attempts >= 0 ? r.attempts : 0,
    retryAfterSeconds: typeof r.retry_after === 'number' && Number.isFinite(r.retry_after) && r.retry_after >= 0 ? r.retry_after : 0,
  }
}

const warnedUnavailableRateLimitRpcs = new Set<string>()

function warnUnavailable(name: string, _error: unknown): void {
  // PostgREST errors may include request identifiers or sensitive details.
  // Emit a bounded, non-sensitive diagnostic rather than the raw error.
  if (warnedUnavailableRateLimitRpcs.has(name)) return
  warnedUnavailableRateLimitRpcs.add(name)
  console.warn(`[authSecurity] ${name} unavailable; check RPC grants and migrations`)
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
      return failOpenVerdict()
    }
    const verdict = normalizeRateLimitRows(data)
    if (verdict) return verdict
    warnUnavailable('check_auth_rate_limit', 'invalid RPC response')
    return failOpenVerdict()
  } catch (err) {
    warnUnavailable('check_auth_rate_limit', err)
    return failOpenVerdict()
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
      return failOpenVerdict()
    }
    const verdict = normalizeRateLimitRows(data)
    if (verdict) return verdict
    warnUnavailable('record_auth_failure', 'invalid RPC response')
    return failOpenVerdict()
  } catch (err) {
    warnUnavailable('record_auth_failure', err)
    return failOpenVerdict()
  }
}

export async function resetAuthRateLimit(
  identifier: string,
  action: 'login' | 'signup' | 'password_reset',
): Promise<void> {
  try {
    const { error } = await supabase.rpc('reset_auth_rate_limit', { p_identifier: identifier, p_action: action })
    if (error) warnUnavailable('reset_auth_rate_limit', error)
  } catch (error) {
    // Reset remains best-effort, but failures must be diagnosable.
    warnUnavailable('reset_auth_rate_limit', error)
  }
}

// Report only the first telemetry failure per page load to avoid console floods.
// Never print email, metadata, or RPC error details: they may contain PII.
let securityEventLoggingWarningShown = false

function warnSecurityEventLoggingUnavailable(): void {
  if (securityEventLoggingWarningShown) return
  securityEventLoggingWarningShown = true
  console.warn('[authSecurity] Security-event audit logging unavailable; investigate RPC permissions and deployment migrations')
}

export function logSecurityEvent(
  eventType: string,
  email: string | null,
  success: boolean,
  metadata: Record<string, unknown> = {},
): void {
  try {
    void supabase
      .rpc('log_security_event', {
        p_event_type: eventType,
        p_email: email,
        p_metadata: metadata,
        p_success: success,
      })
      .then((result) => {
        // Treat malformed/empty responses as failed audit delivery too.
        if (!result || result.error) warnSecurityEventLoggingUnavailable()
      }, () => {
        warnSecurityEventLoggingUnavailable()
      })
  } catch {
    warnSecurityEventLoggingUnavailable()
  }
}

export function rateLimitMessage(verdict: RateLimitVerdict, noun: string): string {
  const seconds = Number.isFinite(verdict.retryAfterSeconds) && verdict.retryAfterSeconds > 0
    ? verdict.retryAfterSeconds
    : 0
  const mins = Math.max(1, Math.ceil(seconds / 60))
  return `Too many ${noun} attempts. Try again in ${mins} minute${mins === 1 ? '' : 's'}.`
}
