import { describe, expect, it } from 'vitest'
import {
  addDaysToDateString,
  businessDateTimeToUtc,
  dateStringInTimeZone,
  localDateString,
} from '../../../src/lib/appointmentTime'

describe('appointment business-timezone conversion', () => {
  it('converts Lagos business hours to UTC', () => {
    expect(businessDateTimeToUtc('2026-12-28', '09:30', 'Africa/Lagos').toISOString())
      .toBe('2026-12-28T08:30:00.000Z')
  })

  it('uses the correct daylight-saving offset for New York business hours', () => {
    expect(businessDateTimeToUtc('2026-07-10', '09:30', 'America/New_York').toISOString())
      .toBe('2026-07-10T13:30:00.000Z')
    expect(businessDateTimeToUtc('2026-12-10', '09:30', 'America/New_York').toISOString())
      .toBe('2026-12-10T14:30:00.000Z')
  })

  it('uses the business-local calendar date, not the viewer timezone date', () => {
    expect(dateStringInTimeZone(new Date('2026-12-25T23:30:00.000Z'), 'Africa/Lagos'))
      .toBe('2026-12-26')
    expect(localDateString(new Date(2026, 11, 26, 12))).toBe('2026-12-26')
  })

  it('advances date-only keys without local DST drift', () => {
    expect(addDaysToDateString('2026-12-31', 1)).toBe('2027-01-01')
    expect(addDaysToDateString('2027-01-01', 90)).toBe('2027-04-01')
  })

  it('rejects invalid and nonexistent local appointment times', () => {
    expect(() => businessDateTimeToUtc('2026-02-30', '09:00', 'Africa/Lagos')).toThrow()
    expect(() => businessDateTimeToUtc('2026-03-08', '02:30', 'America/New_York')).toThrow()
  })
})
