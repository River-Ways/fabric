import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolveAttendanceDisplay, type AttendanceSessionRow } from '../../../src/lib/attendanceSession'

const TEST_TODAY = new Date().toISOString().slice(0, 10)
const TEST_CHECK_IN = new Date(Date.now() - 60 * 60 * 1000).toISOString()
const TEST_PREVIOUS_DAY = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString().slice(0, 10)
function row(over: Partial<AttendanceSessionRow>): AttendanceSessionRow {
  return { id: 'r1', date: TEST_TODAY, check_in_at: TEST_CHECK_IN, check_out_at: null, work_hours: null, ...over }
}

describe('attendance session resolution', () => {
  it('offers check-in when nothing is open and today is untouched', () => {
    const d = resolveAttendanceDisplay(null, null, '2026-09-21')
    expect(d.state).toBe('not_started')
    expect(d.canCheckIn).toBe(true)
    expect(d.canCheckOut).toBe(false)
  })

  it('same-day open session is active and closable', () => {
    const today = row({ id: 'today' })
    const d = resolveAttendanceDisplay(today, today, TEST_TODAY)
    expect(d.state).toBe('active')
    expect(d.overnight).toBe(false)
    expect(d.canCheckOut).toBe(true)
    expect(d.canCheckIn).toBe(false)
  })

  // The defect this guards: after midnight the row is dated to the previous
  // day, so today is null. Reading today alone would show "not started".
  it('overnight session is active even though today has no row', () => {
    const open = row({ id: 'overnight', date: TEST_PREVIOUS_DAY })
    const d = resolveAttendanceDisplay(null, open, TEST_TODAY)
    expect(d.state).toBe('overnight_active')
    expect(d.overnight).toBe(true)
    expect(d.canCheckOut).toBe(true)
    expect(d.stale).toBe(false)
    // Must not offer a second check-in while a session is open.
    expect(d.canCheckIn).toBe(false)
    expect(d.active?.id).toBe('overnight')
  })

  it('overnight session is detected when today also has an unrelated row', () => {
    const today = row({ id: 'today', date: TEST_TODAY })
    const open = row({ id: 'overnight', date: '2099-01-01' })
    const d = resolveAttendanceDisplay(today, open, TEST_TODAY)
    expect(d.state).toBe('overnight_active')
    expect(d.active?.id).toBe('overnight')
  })

  it('classifies a session older than 24 hours as stale and not normally closable', () => {
    const old = row({ check_in_at: new Date(Date.now() - 25 * 60 * 60 * 1000).toISOString() })
    const d = resolveAttendanceDisplay(null, old, '2026-09-22')
    expect(d.state).toBe('stale')
    expect(d.canCheckOut).toBe(false)
    expect(d.canResolveStale).toBe(true)
    expect(d.stale).toBe(true)
  })

  it('reports completed once today is checked out', () => {
    const today = row({ check_out_at: new Date(Date.now() - 30 * 60 * 1000).toISOString(), work_hours: 9 })
    const d = resolveAttendanceDisplay(today, null, TEST_TODAY)
    expect(d.state).toBe('completed')
    expect(d.canCheckIn).toBe(false)
    expect(d.canCheckOut).toBe(false)
    expect(d.stale).toBe(false)
    expect(d.canResolveStale).toBe(false)
    expect(d.active?.work_hours).toBe(9)
  })

  it('ignores a closed row passed as the open session', () => {
    const closed = row({ check_out_at: new Date(Date.now() - 30 * 60 * 1000).toISOString() })
    const d = resolveAttendanceDisplay(null, closed, TEST_TODAY)
    expect(d.state).toBe('not_started')
    expect(d.canCheckIn).toBe(true)
  })

  it('ignores a row with no check-in', () => {
    const d = resolveAttendanceDisplay(null, row({ check_in_at: null }), TEST_TODAY)
    expect(d.state).toBe('not_started')
    expect(d.canCheckIn).toBe(true)
  })

  it('never allows both check-in and check-out at once', () => {
    const cases: Array<[AttendanceSessionRow | null, AttendanceSessionRow | null]> = [
      [null, null],
      [row({}), row({})],
      [null, row({ date: '2098-12-31' })],
      [row({ check_out_at: '2026-09-21T17:00:00Z' }), null],
    ]
    for (const [today, open] of cases) {
      const d = resolveAttendanceDisplay(today, open, '2026-09-22')
      expect(d.canCheckIn && d.canCheckOut).toBe(false)
    }
  })
})

// The server rule that the resolver above mirrors. These assert the shape of
// clock_out_staff in the migration, because the failure mode is a *server*
// branch that looks correct in isolation but contradicts the overnight fix.
describe('clock_out_staff idempotency contract', () => {
  const migration = readFileSync(
    'supabase/migrations/20260924193007_overnight_clock_out_repair.sql',
    'utf8',
  )
  const staleRecoveryMigration = readFileSync(
    'supabase/migrations/20261008160000_stale_attendance_session_recovery.sql',
    'utf8',
  )

  it('provides an explicit stale-session recovery RPC', () => {
    expect(staleRecoveryMigration).toContain('resolve_stale_attendance_session')
    expect(staleRecoveryMigration).toContain("source','stale_session_recovery'")
    expect(staleRecoveryMigration).toContain('max_session_hours')
  })

  it('resolves the open session by state, not by the current date', () => {
    // The open-session lookup must not be date-keyed — that is the original bug.
    const openLookup = migration.slice(migration.indexOf('The session to close is the OPEN one'))
    expect(openLookup).toContain('check_out_at is null')
    expect(openLookup.slice(0, 600)).not.toMatch(/and\s+date\s*=\s*v_local_date/)
  })

  it('resolves the duplicate case by recency, not by today\'s date', () => {
    // The duplicate branch is the part that was date-keyed and therefore raised
    // NOT_CLOCKED_IN for an overnight double-tap. It must key on check_out_at
    // recency, bounded so a long-closed session is not reported as a duplicate.
    const dupStart = migration.indexOf('A repeat clock-out on a session closed')
    const dupEnd = migration.indexOf("message='NOT_CLOCKED_IN'", dupStart)
    expect(dupStart).toBeGreaterThan(-1)
    const dupBranch = migration.slice(dupStart, dupEnd)
    expect(dupBranch).toContain('check_out_at is not null')
    expect(dupBranch).toContain('check_out_at > v_now - make_interval(hours => v_max_hours)')
    expect(dupBranch).not.toMatch(/and\s+date\s*=\s*v_local_date/)
  })

  it('no longer declares the date variable the buggy lookup depended on', () => {
    // Leaving v_local_date in place invites the date-keyed lookup back.
    expect(migration).not.toMatch(/^\s*v_local_date\s+date;/m)
  })

  it('keeps the abandoned-session guard distinct from the duplicate path', () => {
    // A 20-day-old open session must be refused (STALE_SESSION), not closed with
    // an invented duration and not silently reported as a duplicate.
    expect(migration).toContain("message='STALE_SESSION'")
    const staleAt = migration.indexOf("message='STALE_SESSION'")
    const dupAt = migration.indexOf('A repeat clock-out on a session closed')
    expect(dupAt).toBeLessThan(staleAt)
  })
})

// The single-open-session invariant. Reproduced on postgres:15: with one open
// session 25h old, clock_out_staff raised STALE_SESSION while clock_in_staff
// happily created a SECOND open row — leaving a timer no normal action cleared.
describe('attendance single-open-session invariant', () => {
  const invariantMigration = readFileSync(
    'supabase/migrations/20261008170000_attendance_single_open_session_invariant.sql',
    'utf8',
  )

  it('clock_in resolves the blocking session by open state, not by today\'s date', () => {
    // The duplicate was created because the guard only looked for a row dated
    // today, so an abandoned earlier-day session was invisible to it.
    const body = invariantMigration.slice(
      invariantMigration.indexOf('create or replace function public.clock_in_staff'),
      invariantMigration.indexOf('create or replace function public.supersede_abandoned'),
    )
    expect(body).toContain('check_out_at is null')
    // It must not reintroduce a date-keyed open-session lookup.
    const openLookup = body.slice(body.indexOf('The session that can block a check-in'))
    expect(openLookup.slice(0, 700)).not.toMatch(/check_out_at\s+is\s+null\s+and\s+date\s*=/)
  })

  it('a live open session still returns duplicate:true so a double-tap stays idempotent', () => {
    const body = invariantMigration.slice(
      invariantMigration.indexOf('create or replace function public.clock_in_staff'),
      invariantMigration.indexOf('create or replace function public.supersede_abandoned'),
    )
    expect(body).toContain("'duplicate',true")
    // The duplicate branch must be bounded by the maximum so an abandoned
    // session is superseded rather than reported as an active duplicate.
    expect(body).toContain('check_in_at >= v_now - make_interval(hours => v_max_hours)')
  })

  it('clock_out clears any other abandoned open session, so none is left stranded', () => {
    const body = invariantMigration.slice(
      invariantMigration.indexOf('create or replace function public.clock_out_staff'),
    )
    expect(body).toContain('supersede_abandoned_attendance_sessions(v_staff.id, v_record.id)')
  })

  it('explicit recovery repairs every abandoned session, not just the newest', () => {
    const body = invariantMigration.slice(
      invariantMigration.indexOf('create or replace function public.resolve_stale_attendance_session'),
    )
    // A loop over open sessions is what makes recovery finish the job.
    expect(body).toMatch(/for\s+v_record\s+in/)
    expect(body).toContain('v_repaired')
    expect(body).toContain("'repaired',v_repaired")
  })

  it('recovery still distinguishes stale from healthy from absent', () => {
    const body = invariantMigration.slice(
      invariantMigration.indexOf('create or replace function public.resolve_stale_attendance_session'),
    )
    expect(body).toContain("message='SESSION_NOT_STALE'")
    expect(body).toContain("message='NOT_CLOCKED_IN'")
  })

  it('never invents time: every superseded session is capped at the maximum', () => {
    expect(invariantMigration).toContain('make_interval(hours => v_max_hours)')
    expect(invariantMigration).toContain('round(v_max_hours::numeric,2)')
    expect(invariantMigration).not.toMatch(/work_hours\s*=\s*round\(v_hours::numeric,2\),\s*verification_reason='Superseded/)
  })

  it('keeps the privileged helper closed to clients', () => {
    expect(invariantMigration).toContain(
      'revoke all on function public.supersede_abandoned_attendance_sessions(uuid,uuid) from public,anon,authenticated',
    )
  })
})

// The STALE_SESSION branch is a *user-recoverable* state, not an escalation.
// The message originally told the user to "ask an admin to correct it" while a
// self-service recovery control existed on the same page — the two contradicted
// each other and the copy was the only instruction the user saw in the toast.
describe('stale session is self-serviceable', () => {
  const attendance = readFileSync('src/pages/Attendance.tsx', 'utf8')
  const quickAction = readFileSync('src/components/AttendanceQuickAction.tsx', 'utf8')

  it('offers the user a recovery action rather than an admin escalation', () => {
    expect(quickAction).toContain('resolve_stale_attendance_session')
    expect(quickAction).toContain('Resolve stale session')
  })

  it('the STALE_SESSION message points at that recovery action', () => {
    const staleBranch = attendance.slice(attendance.indexOf("message.includes('STALE_SESSION')"))
    expect(staleBranch.slice(0, 220)).toContain('Resolve stale session')
  })

  it('no longer tells the user to ask an admin', () => {
    // The recovery RPC is granted to authenticated, so no admin is needed.
    expect(attendance).not.toMatch(/Ask an admin/i)
  })

  it('caps recorded time at the maximum rather than inventing a duration', () => {
    expect(quickAction).toMatch(/records no more than 24 hours/)
  })
})


describe('attendance dashboard quick action query contract', () => {
  const quickAction = readFileSync('src/components/AttendanceQuickAction.tsx', 'utf8')

  it('bounds the today-row lookup so legacy duplicate daily records cannot block the open-session query', () => {
    const todayLookupStart = quickAction.indexOf("businessDateKey(new Date(), timezone)")
    const todayLookupEnd = quickAction.indexOf('if (error) throw error', todayLookupStart)
    expect(todayLookupStart).toBeGreaterThan(-1)
    const todayLookup = quickAction.slice(quickAction.lastIndexOf("from('attendance_records')", todayLookupStart), todayLookupEnd)
    expect(todayLookup).toContain(".order('check_in_at', { ascending: false, nullsFirst: false })")
    expect(todayLookup).toContain('.limit(1)')
    expect(todayLookup).toContain('.maybeSingle()')
  })

  it('pauses clock actions and clears stale state when a load fails', () => {
    expect(quickAction).toContain('setToday(null)')
    expect(quickAction).toContain('setOpenSession(null)')
    expect(quickAction).toContain('setLoadError(true)')
    expect(quickAction).toContain('if (loadError) return')
    expect(quickAction).toContain('clock actions are paused')
  })


  it('renders a live HH:MM:SS timer by default and supports saved timer settings', () => {
    expect(quickAction).toContain("return String(hours).padStart(2, '0') + ':' + String(minutes).padStart(2, '0') + ':' + String(secs).padStart(2, '0')")
    expect(quickAction).toContain("const TIMER_SETTINGS_KEY = 'avenize.workTimerSettings.v1'")
    expect(quickAction).toContain('Timer settings')
    expect(quickAction).toContain('Long-session reminder')
    expect(quickAction).toContain('Enable browser timer reminders')
  })

  it('keeps timer preferences separate between signed-in accounts on a shared device', () => {
    expect(quickAction).toContain('const { staff, session } = useAuth()')
    expect(quickAction).toContain('`${TIMER_SETTINGS_KEY}.${session.user.id}`')
    expect(quickAction).toContain('window.localStorage.getItem(key)')
    expect(quickAction).toContain('window.localStorage.setItem(timerSettingsKey, JSON.stringify(next))')
    expect(quickAction).toContain('useEffect(() => { setTimerSettings(readTimerSettings(timerSettingsKey)) }, [timerSettingsKey])')
  })

  it('automatically invokes the bounded stale-session recovery once per session', () => {
    expect(quickAction).toContain('recoveredSessionRef.current === active.id')
    expect(quickAction).toContain('void recoverStale()')
    expect(quickAction).toContain("supabase.rpc('resolve_stale_attendance_session'")
  })

  it('loads the open session independently of the current date', () => {
    const openLookupStart = quickAction.indexOf('// Also fetch the OPEN session')
    const openLookupEnd = quickAction.indexOf('setOpenSession', openLookupStart)
    const openLookup = quickAction.slice(openLookupStart, openLookupEnd)
    expect(openLookup).toContain(".is('check_out_at', null)")
    expect(openLookup).toContain('.limit(1)')
    expect(openLookup).not.toContain("businessDateKey(new Date(), timezone)")
  })
})


describe('attendance page fail-closed loading behavior', () => {
  const attendancePage = readFileSync('src/pages/Attendance.tsx', 'utf8')

  it('clears stale records and pauses check-in/out when the refresh fails', () => {
    expect(attendancePage).toContain('setToday(null)')
    expect(attendancePage).toContain('setRecords([])')
    expect(attendancePage).toContain('setLoadError(true)')
    expect(attendancePage).toContain('Session state unavailable. Clock actions are paused.')
    expect(attendancePage).toContain('loadError?')
    expect(attendancePage).toContain('setLoading(true); setLoadError(false); setToday(null); setRecords([])')
    expect(attendancePage).toContain('Checking current session…')
  })

  it('ignores stale attendance responses after the signed-in identity changes', () => {
    expect(attendancePage).toContain('const loadRequestRef=useRef(0)')
    expect(attendancePage).toContain('const requestId=++loadRequestRef.current')
    expect(attendancePage).toContain('if(requestId!==loadRequestRef.current)return')
    expect(attendancePage).toContain('if(!session||!staffId||!businessId)')
    expect(attendancePage).toContain('if(requestId===loadRequestRef.current)setLoading(false)')
  })

  it('stops attendance queue replay if the signed-in account changes mid-sync', () => {
    expect(attendancePage).toContain('const activeUserIdRef=useRef(userId)')
    expect(attendancePage).toContain('if(activeUserIdRef.current!==userId)return')
  })

  it('scopes offline queue replay and pending counts to the current account', () => {
    expect(attendancePage).toContain('const loadRequestRef=useRef(0); const userId=session?.user?.id || \'\'')
    expect(attendancePage).toContain('if(!navigator.onLine||!userId)return')
    expect(attendancePage).toContain('[load,showToast,userId]')
    expect(attendancePage).toContain('setQueued(getPresenceQueue(userId).length)')
  })
  
  it('does not claim offline success if local queue storage fails', () => {
    expect(attendancePage).toContain('Offline storage is unavailable. This attendance event was not saved')
    expect(attendancePage).toContain('Network interrupted and offline storage is unavailable')
  })

  it('binds clock actions to the identity and workspace that initiated them', () => {
    expect(attendancePage).toContain('const activeScopeRef=useRef({userId,staffId:staff?.id,businessId})')
    expect(attendancePage).toContain('if(!session||!userId||!staff?.id||!businessId)return')
    expect(attendancePage).toContain('activeScopeRef.current.businessId!==actionScope.businessId')
  })

})
