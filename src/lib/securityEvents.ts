// ============================================
// SECURITY EVENTS — the caller's own account activity
// ============================================
// Canonical client for my_security_events (20261008170000). One module owns
// this contract so the Security settings page never carries a raw RPC
// reference, and so the event vocabulary is defined in exactly one place.
//
// Scope: this reads ONLY the caller's own events. There is deliberately no
// variant that takes a user id — a "look at another member's security events"
// surface would be a new authorization decision, not a reuse of this one.
// ============================================

import { supabase } from './supabase'

export interface SecurityEvent {
  id: string
  event_type: string
  success: boolean
  created_at: string
  metadata: Record<string, unknown>
}

/** Event types written by the auth protocol (zzz_auth_protocol_repair.sql). */
export const SECURITY_EVENT_TYPES = [
  'login_failed',
  'login_success',
  'signup_attempt',
  'logout',
  'password_change',
  'mfa_enabled',
  'mfa_disabled',
  'passkey_registered',
  'passkey_revoked',
] as const

export type SecurityEventType = (typeof SECURITY_EVENT_TYPES)[number]

const EVENT_LABELS: Record<string, string> = {
  login_failed: 'Failed sign-in attempt',
  login_success: 'Signed in',
  signup_attempt: 'Account signup',
  logout: 'Signed out',
  password_change: 'Password changed',
  mfa_enabled: 'Two-factor authentication enabled',
  mfa_disabled: 'Two-factor authentication disabled',
  passkey_registered: 'Passkey added',
  passkey_revoked: 'Passkey removed',
}

/**
 * Human label for an event type. Unknown types are humanised rather than
 * dropped, so a newly added server event is still legible instead of blank.
 */
export function securityEventLabel(eventType: string): string {
  const known = EVENT_LABELS[eventType]
  if (known) return known
  return eventType
    .split('_')
    .filter(Boolean)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(' ')
}

export type SecurityEventTone = 'danger' | 'success' | 'neutral'

/**
 * Visual tone for an event. A failed attempt is the one thing a user must be
 * able to spot while scanning, so failure wins over the event type.
 */
export function securityEventTone(event: Pick<SecurityEvent, 'event_type' | 'success'>): SecurityEventTone {
  if (!event.success) return 'danger'
  if (event.event_type === 'login_success' || event.event_type === 'signup_attempt') return 'success'
  return 'neutral'
}

/**
 * Load the caller's own security events, newest first.
 *
 * `ok: false` means the panel could not determine the truth — the RPC is absent
 * (migration not applied) or the request failed. That distinction matters: the
 * page previously rendered "No sign-in activity recorded yet" for an
 * unavailable source, which asserts a clean account history the app cannot
 * actually vouch for. Security telemetry is informational, never load-bearing,
 * so a failure is reported as unknown rather than raised as a page error.
 */
export type SecurityEventsResult = { events: SecurityEvent[]; ok: boolean }

export async function fetchMySecurityEvents(limit = 50): Promise<SecurityEventsResult> {
  const { data, error } = await supabase.rpc('my_security_events', { p_limit: limit })
  if (error) {
    console.warn('[securityEvents] my_security_events unavailable (migration may not be applied):', error)
    return { events: [], ok: false }
  }
  return { events: (Array.isArray(data) ? data : []) as SecurityEvent[], ok: true }
}
