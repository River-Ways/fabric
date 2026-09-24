// "Which work session is the user in right now?"
//
// Mirrors the server rule in clock_out_staff: the session to close is the OPEN
// one, not "today's row". A shift that crosses midnight keeps its row dated to
// the check-in day, so a client that only reads today's date shows
// "your workday has not started" after midnight and offers Check in instead of
// Check out — stranding a night-shift worker.
//
// The server is authoritative; this decides only what the UI offers.

export interface AttendanceSessionRow {
  id: string
  date: string
  check_in_at: string | null
  check_out_at: string | null
  work_hours?: number | null
}

export type AttendanceState =
  | 'not_started'
  | 'active'
  | 'overnight_active'
  | 'completed'

export interface AttendanceDisplay {
  state: AttendanceState
  /** The row the timer/status should read: the open session when there is one. */
  active: AttendanceSessionRow | null
  /** True when the open session began on an earlier calendar day. */
  overnight: boolean
  canCheckIn: boolean
  canCheckOut: boolean
}

/**
 * @param today       the row for the business-local current date, if any
 * @param openSession the most recent row with a check-in and no check-out
 * @param todayKey    the business-local current date (YYYY-MM-DD). Required
 *                    because `today` is null after midnight, which is exactly
 *                    when overnight detection matters.
 */
export function resolveAttendanceDisplay(
  today: AttendanceSessionRow | null,
  openSession: AttendanceSessionRow | null,
  todayKey: string,
): AttendanceDisplay {
  const open = openSession && openSession.check_in_at && !openSession.check_out_at ? openSession : null

  if (open) {
    const overnight = open.date !== todayKey
    return {
      state: overnight ? 'overnight_active' : 'active',
      active: open,
      overnight,
      // Never offer a second check-in while a session is open: that is how a
      // duplicate row gets created.
      canCheckIn: false,
      canCheckOut: true,
    }
  }

  const completedToday = Boolean(today?.check_in_at && today?.check_out_at)
  return {
    state: completedToday ? 'completed' : 'not_started',
    active: completedToday ? today : null,
    overnight: false,
    canCheckIn: !completedToday,
    canCheckOut: false,
  }
}
