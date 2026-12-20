/**
 * Human-facing copy for a failed sign-in or sign-up attempt.
 *
 * The auth surfaces previously rendered the provider's own message verbatim.
 * When the build has no Supabase configuration the client points at a host that
 * does not exist, so every attempt fails at the network layer and the customer
 * was shown `Failed to fetch` — a developer string that names no cause and
 * offers no action. That is a dead end on the single most important path.
 *
 * This is a pure helper: no I/O, no DOM, no `import.meta.env`. The caller passes
 * whether the build is configured, which keeps it testable and keeps the
 * configuration check in one place (`src/lib/supabase.ts`).
 *
 * Rule: never blame the customer's credentials for a failure that is not about
 * their credentials, and never replace a genuinely actionable provider message
 * with a vaguer one.
 */

import { classifyError } from './errorClassification'

export interface AuthFailureOptions {
  /** Whether this build carries a Supabase URL and publishable key. */
  configured: boolean
  /**
   * Copy for an unrecognised failure. A caller whose operation has specific
   * recovery guidance (a passkey fallback, a resend) supplies it, so a device
   * error is not described as an outage.
   */
  fallback?: string
}

export const AUTH_COPY = {
  notConnected:
    'This deployment of Avenize is not connected to its service yet, so signing in cannot work. Please contact support and tell them the app is not configured.',
  unreachable: 'We could not reach Avenize. Check your internet connection and try again.',
  temporary: 'Avenize is temporarily unavailable. Please try again in a moment.',
  badCredentials: 'That email and password do not match an account.',
  unconfirmed: 'Confirm your email address first — we sent you a link when you signed up.',
  rateLimited: 'Too many attempts. Wait a few minutes, then try again.',
  expiredLink: 'That link has expired or was already used. Request a new one.',
  alreadyRegistered: 'An account with that email already exists. Sign in instead.',
} as const

/** The message text of anything thrown or returned as an auth error. */
function rawMessage(error: unknown): string {
  if (typeof error === 'string') return error.trim()
  if (error && typeof error === 'object' && 'message' in error) {
    const message = (error as { message?: unknown }).message
    if (typeof message === 'string') return message.trim()
  }
  return ''
}

/**
 * A transport failure leaves no message worth showing: `Failed to fetch`,
 * `Load failed`, `NetworkError when attempting to fetch resource`. Showing any
 * of them is worse than showing our own sentence.
 */
function isTransportNoise(message: string): boolean {
  return /failed to fetch|load failed|networkerror|network error|err_name_not_resolved|nxdomain|fetch failed|typeerror/i.test(
    message
  )
}

/**
 * A bare error name or code is not something a customer can act on:
 * `NotSupportedError`, `PGRST202`, `DOMException`. Recognised by shape — a
 * single unspaced token, or an `…Error` identifier — because the provider's
 * sentence-like messages must survive.
 */
function isIdentifier(message: string): boolean {
  if (/^[A-Za-z0-9_.-]*Error$/.test(message)) return true
  return !/\s/.test(message) && message.length <= 40
}

export function describeAuthFailure(error: unknown, options: AuthFailureOptions): string {
  const fallback = options.fallback || AUTH_COPY.temporary

  // A build without configuration cannot reach any project. This is the
  // deployment's fault, not the customer's, and it must say so plainly.
  if (!options.configured) return AUTH_COPY.notConnected

  const message = rawMessage(error)
  const { category, reason } = classifyError(error)

  if (category === 'network') return AUTH_COPY.unreachable
  if (category === 'supabase') return AUTH_COPY.temporary

  if (category === 'auth') {
    switch (reason) {
      case 'bad email/password':
        return AUTH_COPY.badCredentials
      case 'unconfirmed email':
        return AUTH_COPY.unconfirmed
      case 'rate limited':
        return AUTH_COPY.rateLimited
      case 'invalid/expired token':
        return AUTH_COPY.expiredLink
      case 'duplicate signup':
        return AUTH_COPY.alreadyRegistered
      default:
        // e.g. "provider is not enabled", "email address is invalid" — the
        // provider's sentence is already specific and actionable.
        return message || AUTH_COPY.temporary
    }
  }

  if (category === 'validation' || category === 'user' || category === 'expected' || category === 'payment') {
    return message || fallback
  }

  // Anything unrecognised is still shown, unless it is transport noise or a
  // bare error identifier — those actively mislead or mean nothing to a customer.
  if (message && !isTransportNoise(message) && !isIdentifier(message)) return message
  return fallback
}
