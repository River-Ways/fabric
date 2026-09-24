// Single source of truth for the "which calendar day is it for this business"
// question on the client.
//
// The database already answers this authoritatively: `clock_in_staff` /
// `clock_out_staff` compute the attendance row's `date` with
// `(now at time zone coalesce(policy.timezone, 'Africa/Lagos'))::date`.
// The client previously recomputed "today" from a hardcoded 'Africa/Lagos',
// so for any business whose policy timezone has a different UTC offset the UI
// looked for a row dated a different day than the one the server wrote —
// clock-ins appeared not to register.
//
// This module mirrors the SQL `coalesce(..., 'Africa/Lagos')` exactly, so
// behaviour for Lagos businesses is bit-identical.

export const DEFAULT_BUSINESS_TIMEZONE = 'Africa/Lagos'

/**
 * Validates a candidate IANA zone and falls back to the canonical default.
 * A malformed zone would otherwise make Intl throw and blank the page.
 */
export function resolveBusinessTimezone(candidate?: string | null): string {
  const zone = (candidate ?? '').trim()
  if (!zone) return DEFAULT_BUSINESS_TIMEZONE
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: zone })
    return zone
  } catch {
    return DEFAULT_BUSINESS_TIMEZONE
  }
}

/**
 * The business-local calendar date as `YYYY-MM-DD` — the same key the
 * database stores in `attendance_records.date`.
 */
export function businessDateKey(now: Date, timezone?: string | null): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: resolveBusinessTimezone(timezone),
  }).format(now)
}
