// Pure helpers retained for auth-protocol tests and user-facing retry copy.
//
// Client-side email-keyed lockout RPCs were intentionally removed: a browser
// must never be able to poison another user's lockout state. Password login,
// signup and recovery use Supabase Auth's native throttling. Passkey ceremonies
// use the server-side, IP-fingerprinted consume_auth_rate_limit RPC.

export interface RateLimitVerdict {
  allowed: boolean
  attempts: number
  retryAfterSeconds: number
}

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

export function rateLimitMessage(verdict: RateLimitVerdict, noun: string): string {
  const mins = Math.max(1, Math.ceil(verdict.retryAfterSeconds / 60))
  return `Too many ${noun} attempts. Try again in ${mins} minute${mins === 1 ? '' : 's'}.`
}
