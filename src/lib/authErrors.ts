/**
 * User-facing copy for Supabase Auth failures.
 *
 * Supabase returns provider text (`error.message`) written for developers, not
 * customers: "Invalid login credentials", "Failed to fetch", "Email not
 * confirmed". Rendering it directly is confusing, and it echoes provider detail
 * Avenize does not control.
 *
 * This module maps the cases Avenize can act on to deliberate copy and returns
 * the caller's fallback for anything unrecognised. It never returns the raw
 * provider message, so an unexpected failure cannot leak internal detail,
 * tokens or account state.
 *
 * Network detection delegates to errorClassification so the codebase keeps one
 * definition of "this was a transport failure".
 */
import { classifyError } from './errorClassification'

export const AUTH_NETWORK_MESSAGE =
  'We could not reach the account service. Check your connection and try again.'

const AUTH_CASE_COPY: Array<[RegExp, string]> = [
  [/invalid login credentials|invalid_grant|invalid credentials/i, 'That email and password do not match. Check them and try again.'],
  [/email not confirmed|email_not_confirmed/i, 'Confirm your email address first — we sent you a link when you signed up.'],
  [/should be different from the old password|same_password/i, 'Your new password must be different from your current one.'],
  [/password should be at least|weak password|password is too weak/i, 'Choose a stronger password: at least 8 characters, mixing letters and numbers.'],
  [/already registered|already been registered|user_already_exists/i, 'An account already exists for that email. Sign in instead, or reset your password.'],
  [/token has expired|otp_expired|invalid or has expired|link is invalid/i, 'That link has expired or was already used. Request a new one.'],
  [/auth session missing|session_not_found/i, 'Your session has ended. Sign in again to continue.'],
  [/rate limit|too many requests|over_email_send_rate_limit|too many attempts/i, 'Too many attempts. Wait a minute and try again.'],
]

function readMessage(error: unknown): string {
  if (!error) return ''
  if (typeof error === 'string') return error
  if (typeof error === 'object') {
    const message = (error as { message?: unknown }).message
    return typeof message === 'string' ? message : ''
  }
  return ''
}

export function getAuthErrorMessage(
  error: unknown,
  fallback: string,
  networkMessage: string = AUTH_NETWORK_MESSAGE,
): string {
  if (classifyError(error).category === 'network') return networkMessage
  const message = readMessage(error)
  if (!message) return fallback
  for (const [pattern, copy] of AUTH_CASE_COPY) {
    if (pattern.test(message)) return copy
  }
  return fallback
}
