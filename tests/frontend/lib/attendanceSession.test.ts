import { describe, expect, it } from 'vitest'
import { resolveAttendanceDisplay, type AttendanceSessionRow } from '../../../src/lib/attendanceSession'

function row(over: Partial<AttendanceSessionRow>): AttendanceSessionRow {
  return { id: 'r1', date: '2026-09-21', check_in_at: '2026-09-21T08:00:00Z', check_out_at: null, work_hours: null, ...over }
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
    const d = resolveAttendanceDisplay(today, today, '2026-09-21')
    expect(d.state).toBe('active')
    expect(d.overnight).toBe(false)
    expect(d.canCheckOut).toBe(true)
    expect(d.canCheckIn).toBe(false)
  })

  // The defect this guards: after midnight the row is dated to the previous
  // day, so today is null. Reading today alone would show "not started".
  it('overnight session is active even though today has no row', () => {
    const open = row({ id: 'overnight', date: '2026-09-21' })
    const d = resolveAttendanceDisplay(null, open, '2026-09-22')
    expect(d.state).toBe('overnight_active')
    expect(d.overnight).toBe(true)
    expect(d.canCheckOut).toBe(true)
    // Must not offer a second check-in while a session is open.
    expect(d.canCheckIn).toBe(false)
    expect(d.active?.id).toBe('overnight')
  })

  it('overnight session is detected when today also has an unrelated row', () => {
    const today = row({ id: 'today', date: '2026-09-22' })
    const open = row({ id: 'overnight', date: '2026-09-21' })
    const d = resolveAttendanceDisplay(today, open, '2026-09-22')
    expect(d.state).toBe('overnight_active')
    expect(d.active?.id).toBe('overnight')
  })

  it('reports completed once today is checked out', () => {
    const today = row({ check_out_at: '2026-09-21T17:00:00Z', work_hours: 9 })
    const d = resolveAttendanceDisplay(today, null, '2026-09-21')
    expect(d.state).toBe('completed')
    expect(d.canCheckIn).toBe(false)
    expect(d.canCheckOut).toBe(false)
    expect(d.active?.work_hours).toBe(9)
  })

  it('ignores a closed row passed as the open session', () => {
    const closed = row({ check_out_at: '2026-09-21T17:00:00Z' })
    const d = resolveAttendanceDisplay(null, closed, '2026-09-21')
    expect(d.state).toBe('not_started')
    expect(d.canCheckIn).toBe(true)
  })

  it('ignores a row with no check-in', () => {
    const d = resolveAttendanceDisplay(null, row({ check_in_at: null }), '2026-09-21')
    expect(d.state).toBe('not_started')
    expect(d.canCheckIn).toBe(true)
  })

  it('never allows both check-in and check-out at once', () => {
    const cases: Array<[AttendanceSessionRow | null, AttendanceSessionRow | null]> = [
      [null, null],
      [row({}), row({})],
      [null, row({ date: '2026-09-20' })],
      [row({ check_out_at: '2026-09-21T17:00:00Z' }), null],
    ]
    for (const [today, open] of cases) {
      const d = resolveAttendanceDisplay(today, open, '2026-09-22')
      expect(d.canCheckIn && d.canCheckOut).toBe(false)
    }
  })
})
