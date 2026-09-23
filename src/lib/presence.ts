/**
 * Canonical attendance/presence client logic.
 *
 * WHY THIS MODULE EXISTS
 * ----------------------
 * Attendance had TWO independent implementations of the same actions:
 *
 *   • src/pages/Attendance.tsx + src/components/AttendanceQuickAction.tsx
 *     call the canonical server RPCs clock_in_staff / clock_out_staff, which
 *     write attendance_records.check_in_at / check_out_at (timestamptz),
 *     stamp business_id + server evidence, and append an attendance_events row.
 *
 *   • src/pages/HumanResources.tsx AttendanceTab wrote the LEGACY text columns
 *     (check_in / check_out TIME) directly, never set check_in_at / check_out_at.
 *
 * Because clock_out_staff locates the open session by `check_in_at`, a
 * check-in performed through the HR tab was invisible to the canonical
 * clock-out, which raised NOT_CLOCKED_IN — the reported "clock-out is broken".
 * The inverse also stranded sessions open, and HR check-in hit the
 * (staff_id, date) unique index on any second attempt of the day.
 *
 * Every attendance write MUST go through this module so the two paths cannot
 * diverge again. The server RPC is the single source of truth; this module
 * only assembles the payload, handles offline queueing, and maps errors.
 */
import { supabase } from './supabase'
import { enqueuePresenceAction, presenceNetworkState } from './presenceQueue'

export type PresenceKind = 'clock_in' | 'clock_out'

export type PresenceOutcome =
  | { ok: true; queued: false; data: Record<string, unknown> }
  | { ok: true; queued: true }
  | { ok: false; message: string }

/**
 * Day key in the business timezone. The server derives the attendance `date`
 * from the business's attendance_policies.timezone, so the client must use the
 * same basis or it will look for the wrong row near midnight.
 */
export function localDayKey(timeZone = 'Africa/Lagos'): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone }).format(new Date())
}

/**
 * The server's timezone fallback, used only when a business has no policy row.
 * Kept as an exported constant so the client default and the SQL literal
 * `coalesce(v_policy.timezone,'Africa/Lagos')` are visibly the same value.
 */
export const SERVER_TIMEZONE_FALLBACK = 'Africa/Lagos'

function isValidTimeZone(tz: unknown): tz is string {
  if (typeof tz !== 'string' || !tz.trim()) return false
  // Intl throws RangeError on an unknown zone. A stored value that the runtime
  // cannot resolve must not be handed to Intl, and must not silently become the
  // server fallback either — see readBusinessTimezone.
  try {
    new Intl.DateTimeFormat('en-CA', { timeZone: tz })
    return true
  } catch {
    return false
  }
}

export type BusinessTimezone = {
  /** The zone the server will use to derive the attendance date. */
  timeZone: string
  /** True when the zone came from a real policy row rather than the fallback. */
  resolved: boolean
}

/**
 * Resolve the business timezone from the SAME source the server reads:
 * `attendance_policies.timezone` for the signed-in staff member's business.
 *
 * WHY THIS EXISTS
 * ---------------
 * `localDayKey()` used to default to a hardcoded `Africa/Lagos`. That is only
 * correct for businesses that happen to be in Lagos. For any business whose
 * policy stores a different zone, the client and the server derived DIFFERENT
 * calendar dates for part of each day, so the "today" row the UI looked for was
 * not the row the server had written — the clock-in appeared to vanish near
 * midnight. The server was already right; the client was guessing.
 *
 * The server remains the sole authority. This reads its input and applies the
 * identical precedence (`policy.timezone`, else `Africa/Lagos`), so the client
 * mirrors the server instead of introducing a second timezone authority.
 *
 * The SELECT is permitted to ordinary staff by `attendance_policies_select`
 * (business membership), not just owners. A missing row is normal — it means no
 * policy has been configured, so the server will use its fallback.
 *
 * An unresolvable stored value is reported as `resolved: false` with the
 * fallback, because `AT TIME ZONE` with an unknown zone raises on the server —
 * so a nonsense stored value cannot be what the server actually used. Passing
 * it through would produce a client date the server never wrote.
 */
export async function readBusinessTimezone(businessId?: string | null): Promise<BusinessTimezone> {
  const fallback: BusinessTimezone = { timeZone: SERVER_TIMEZONE_FALLBACK, resolved: false }
  if (!businessId) return fallback
  try {
    const { data, error } = await supabase
      .from('attendance_policies')
      .select('timezone')
      .eq('business_id', businessId)
      .maybeSingle()
    if (error || !data) return fallback
    const stored = (data as { timezone?: string | null }).timezone
    return isValidTimeZone(stored)
      ? { timeZone: stored, resolved: true }
      : fallback
  } catch {
    // Best-effort: a timezone lookup failure must never block attendance. The
    // fallback matches the server's own fallback, so behaviour stays correct for
    // Lagos businesses and is honestly degraded rather than wrong-by-surprise
    // for others.
    return fallback
  }
}

/** Human-readable message for a canonical presence RPC failure. */
export function presenceErrorMessage(error: unknown): string {
  const message = String((error as { message?: string } | null)?.message ?? '')
  if (message.includes('LOCATION_REQUIRED')) return 'Location is required for this business. Enable location and try again.'
  if (message.includes('OUTSIDE_GEOFENCE')) return 'You are outside the allowed work location.'
  if (message.includes('NOT_CLOCKED_IN')) return 'You do not have an active clock-in to close. Use "Check in" first.'
  if (message.includes('STAFF_NOT_FOUND')) return 'Your staff profile could not be verified. Please sign in again.'
  return 'The action could not be completed. Nothing was silently discarded; try again or reconnect.'
}

function isNetworkFailure(error: unknown): boolean {
  const message = String((error as { message?: string } | null)?.message ?? '')
  return /fetch|network|Failed to/i.test(message)
}

async function readPosition(): Promise<GeolocationPosition | null> {
  if (typeof navigator === 'undefined' || !navigator.geolocation) return null
  try {
    return await new Promise<GeolocationPosition>((resolve, reject) =>
      navigator.geolocation.getCurrentPosition(resolve, reject, {
        enableHighAccuracy: true,
        timeout: 10000,
        maximumAge: 30000,
      }),
    )
  } catch {
    // The server policy decides whether location is actually required.
    return null
  }
}

/** Build the canonical RPC payload; one shape shared by every caller. */
export async function buildPresencePayload(clientEventId?: string): Promise<{ payload: Record<string, unknown>; clientEventId: string }> {
  const id = clientEventId ?? crypto.randomUUID()
  const position = await readPosition()
  return {
    clientEventId: id,
    payload: {
      p_lat: position?.coords.latitude ?? null,
      p_lng: position?.coords.longitude ?? null,
      p_accuracy_meters: position?.coords.accuracy ?? null,
      p_device: typeof navigator === 'undefined' ? null : navigator.userAgent.slice(0, 240),
      p_network_state: presenceNetworkState(),
      p_client_event_id: id,
    },
  }
}

/**
 * Record a clock-in/clock-out through the canonical server RPC.
 *
 * On a network failure the action is queued durably (presenceQueue) and will be
 * synced by Attendance.tsx when connectivity returns — never silently dropped.
 */
export async function performPresenceAction(kind: PresenceKind): Promise<PresenceOutcome> {
  const { payload, clientEventId } = await buildPresencePayload()
  return performPresenceActionWithPayload(kind, payload, clientEventId)
}

/** Same as performPresenceAction but reusing an already-captured payload (offline sync). */
export async function performPresenceActionWithPayload(
  kind: PresenceKind,
  payload: Record<string, unknown>,
  clientEventId: string,
): Promise<PresenceOutcome> {
  const queue = (): PresenceOutcome => {
    enqueuePresenceAction({ kind, payload, id: clientEventId })
    return { ok: true, queued: true }
  }

  if (typeof navigator !== 'undefined' && !navigator.onLine) return queue()

  try {
    const { data, error } = await supabase.rpc(kind === 'clock_in' ? 'clock_in_staff' : 'clock_out_staff', payload)
    if (error) throw error
    return { ok: true, queued: false, data: (data ?? {}) as Record<string, unknown> }
  } catch (error) {
    if (isNetworkFailure(error)) return queue()
    return { ok: false, message: presenceErrorMessage(error) }
  }
}

/** Success toast copy, shared so the two surfaces cannot word it differently. */
export function presenceSuccessMessage(kind: PresenceKind, data: Record<string, unknown>): string {
  const verified = data?.verification_status === 'verified'
  const duplicate = data?.duplicate === true
  if (duplicate) return kind === 'clock_in' ? 'You are already checked in today.' : 'This work session was already closed.'
  if (verified) return kind === 'clock_in' ? 'Checked in — location verified.' : 'Work session recorded and location verified.'
  return kind === 'clock_in' ? 'Checked in. Location evidence is not fully verified.' : 'Work session recorded. Location evidence is not fully verified.'
}

export function presenceQueuedMessage(kind: PresenceKind): string {
  return `${kind === 'clock_in' ? 'Check-in' : 'Check-out'} saved offline. It will sync automatically when you reconnect.`
}

/** Render a canonical timestamp (check_in_at / check_out_at) as a local time, or a dash. */
export function formatPresenceTime(value: string | null | undefined): string {
  if (!value) return '—'
  const parsed = new Date(value)
  if (Number.isNaN(parsed.getTime())) return '—'
  return parsed.toLocaleTimeString('en-NG', { hour: '2-digit', minute: '2-digit' })
}
