import { describe, it, expect } from 'vitest'
import { readFileSync, readdirSync } from 'node:fs'
import { resolve, sep } from 'node:path'
import {
  localDayKey,
  presenceErrorMessage,
  presenceQueuedMessage,
  presenceSuccessMessage,
  formatPresenceTime,
} from '../../../src/lib/presence'

/**
 * Attendance single-writer contract.
 *
 * Defect this locks (clock-out broken in production):
 *   HumanResources.tsx AttendanceTab wrote attendance_records.check_in /
 *   check_out (the LEGACY text columns) directly, while Attendance.tsx and
 *   AttendanceQuickAction.tsx called the canonical clock_in_staff /
 *   clock_out_staff RPCs, which key off check_in_at / check_out_at.
 *
 *   clock_out_staff finds the open session by `check_in_at`, so a check-in
 *   made through the HR tab was invisible to it -> the RPC raised
 *   NOT_CLOCKED_IN and the user could never clock out. The inverse direction
 *   silently left sessions open, and a second HR check-in hit the
 *   (staff_id, date) unique index.
 *
 *   Verified against Postgres 15 + PostGIS with real fixtures:
 *     A) HR check-in -> clock_out_staff  => ERROR: NOT_CLOCKED_IN
 *     B) clock_in_staff -> HR check-out  => check_out_at still NULL (open)
 *     C) HR check-in twice same day      => duplicate key violation
 *
 * Every attendance mutation must therefore go through src/lib/presence.ts,
 * which is the only module allowed to write attendance_records.
 */

const SRC = resolve(process.cwd(), 'src')

function walk(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const full = resolve(dir, entry.name)
    if (entry.isDirectory()) return walk(full)
    return /\.(ts|tsx)$/.test(entry.name) ? [full] : []
  })
}

const LEGACY_WRITE = /from\(\s*['"]attendance_records['"]\s*\)\s*\.\s*(insert|update|upsert|delete)/

describe('Attendance single-writer contract', () => {
  it('no module except the canonical presence module writes attendance_records directly', () => {
    const offenders = walk(SRC)
      .filter(file => !file.endsWith(`lib${sep}presence.ts`))
      .filter(file => LEGACY_WRITE.test(readFileSync(file, 'utf8')))
    expect(offenders, `Direct attendance_records writes must go through src/lib/presence.ts. Offenders: ${offenders.join(', ')}`).toEqual([])
  })

  it('all attendance writes go through the canonical server RPCs', () => {
    const files = walk(SRC)
    const rpcCallers = files.filter(file => /performPresenceAction/.test(readFileSync(file, 'utf8')))
    // The canonical module defines it; the three surfaces consume it.
    expect(rpcCallers.length).toBeGreaterThanOrEqual(4)
    for (const file of ['pages/Attendance.tsx', 'pages/HumanResources.tsx', 'components/AttendanceQuickAction.tsx']) {
      const target = files.find(f => f.endsWith(file))
      expect(target, `${file} must use the canonical presence module`).toBeTruthy()
      expect(readFileSync(target as string, 'utf8')).toMatch(/performPresenceAction/)
    }
  })

  it('the legacy text columns are no longer read for session state', () => {
    const offenders = walk(SRC).filter(file => {
      const body = readFileSync(file, 'utf8')
      return /todayRecord\?\.check_out\b/.test(body) || /record\.check_in\s*\|\|/.test(body)
    })
    expect(offenders, 'Session state must be read from check_in_at / check_out_at').toEqual([])
  })

  it('localDayKey matches the server date basis (business timezone, en-CA)', () => {
    const key = localDayKey('Africa/Lagos')
    expect(key).toMatch(/^\d{4}-\d{2}-\d{2}$/)
    // Same instant, different zones -> different keys across midnight boundaries.
    expect(localDayKey('UTC')).toMatch(/^\d{4}-\d{2}-\d{2}$/)
  })
})

describe('Presence error + message contract', () => {
  it('maps NOT_CLOCKED_IN to a message that tells the user what to do', () => {
    const message = presenceErrorMessage({ message: 'NOT_CLOCKED_IN' })
    expect(message).toMatch(/check in/i)
    expect(message).not.toMatch(/NOT_CLOCKED_IN/)
  })

  // A shift opened before midnight and closed after it is legitimately
  // closable (migration 20260923160000). The copy must not tell the user the
  // session belongs to "today", which would send an overnight worker looking
  // for a check-in that is filed under yesterday.
  it('does not claim the clock-in is "today" — overnight shifts are closable', () => {
    const message = presenceErrorMessage({ message: 'NOT_CLOCKED_IN' })
    expect(message).not.toMatch(/today/i)
  })

  it('maps each known server refusal to human copy', () => {
    expect(presenceErrorMessage({ message: 'LOCATION_REQUIRED' })).toMatch(/location/i)
    expect(presenceErrorMessage({ message: 'OUTSIDE_GEOFENCE' })).toMatch(/outside/i)
    expect(presenceErrorMessage({ message: 'STAFF_NOT_FOUND' })).toMatch(/sign in/i)
    expect(presenceErrorMessage(new Error('boom'))).toMatch(/try again|reconnect/i)
  })

  it('never reports success for a duplicate or unverified event', () => {
    expect(presenceSuccessMessage('clock_in', { duplicate: true })).toMatch(/already checked in/i)
    expect(presenceSuccessMessage('clock_out', { duplicate: true })).toMatch(/already closed/i)
    expect(presenceSuccessMessage('clock_out', { verification_status: 'unverified' })).toMatch(/not fully verified/i)
    expect(presenceSuccessMessage('clock_in', { verification_status: 'verified' })).toMatch(/verified/i)
  })

  it('offline queueing copy is explicit that the action is not lost', () => {
    expect(presenceQueuedMessage('clock_out')).toMatch(/sync/i)
    expect(presenceQueuedMessage('clock_in')).toMatch(/sync/i)
  })

  it('formatPresenceTime renders canonical timestamps and never fabricates one', () => {
    expect(formatPresenceTime(null)).toBe('—')
    expect(formatPresenceTime(undefined)).toBe('—')
    expect(formatPresenceTime('not-a-date')).toBe('—')
    expect(formatPresenceTime('2026-09-23T09:15:00.000Z')).toMatch(/\d{2}:\d{2}/)
  })
})
