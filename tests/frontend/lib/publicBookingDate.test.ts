import { afterAll, beforeAll, describe, expect, it } from 'vitest'
import { formatLocalBookingDate, getBusinessDateTime, getBusinessDayBounds } from '../../../src/lib/publicBookingDate'

const previousTimezone = process.env.TZ

beforeAll(() => {
  process.env.TZ = 'Africa/Lagos'
})

afterAll(() => {
  if (previousTimezone === undefined) delete process.env.TZ
  else process.env.TZ = previousTimezone
})

describe('public booking business-timezone date handling', () => {
  it('preserves the selected calendar date in Nigeria despite its UTC offset', () => {
    const selected = new Date(2026, 11, 11, 0, 0, 0, 0)

    expect(selected.toISOString()).toBe('2026-12-10T23:00:00.000Z')
    expect(formatLocalBookingDate(selected)).toBe('2026-12-11')
  })

  it('uses the business local day, not the visitor browser timezone', () => {
    const selected = new Date(2026, 11, 11, 12, 30, 0)
    const { start, end } = getBusinessDayBounds(selected, 'Africa/Lagos')

    expect(start.toISOString()).toBe('2026-12-10T23:00:00.000Z')
    expect(end.toISOString()).toBe('2026-12-11T23:00:00.000Z')
  })

  it('uses 23-hour business days when daylight saving time begins', () => {
    const selected = new Date(2026, 2, 8, 12, 0, 0)
    const { start, end } = getBusinessDayBounds(selected, 'America/New_York')

    expect(start.toISOString()).toBe('2026-03-08T05:00:00.000Z')
    expect(end.toISOString()).toBe('2026-03-09T04:00:00.000Z')
  })

  it('uses 25-hour business days when daylight saving time ends', () => {
    const selected = new Date(2026, 10, 1, 12, 0, 0)
    const { start, end } = getBusinessDayBounds(selected, 'America/New_York')

    expect(start.toISOString()).toBe('2026-11-01T04:00:00.000Z')
    expect(end.toISOString()).toBe('2026-11-02T05:00:00.000Z')
  })

  it('converts a Lagos business wall-clock appointment to the correct UTC instant', () => {
    const selected = new Date(2026, 11, 11, 12, 0, 0)

    expect(getBusinessDateTime(selected, '09:30', 'Africa/Lagos')?.toISOString())
      .toBe('2026-12-11T08:30:00.000Z')
  })

  it('converts a business wall-clock appointment independently of the visitor timezone', () => {
    const selected = new Date(2026, 11, 11, 12, 0, 0)

    expect(getBusinessDateTime(selected, '09:30', 'America/New_York')?.toISOString())
      .toBe('2026-12-11T14:30:00.000Z')
  })

  it('resolves repeated fall-back wall-clock times to the first occurrence', () => {
    const selected = new Date(2026, 10, 1, 12, 0, 0)

    expect(getBusinessDateTime(selected, '01:30', 'America/New_York')?.toISOString())
      .toBe('2026-11-01T05:30:00.000Z')
  })

  it('rejects a local time skipped by the daylight-saving transition', () => {
    const selected = new Date(2026, 2, 8, 12, 0, 0)

    expect(getBusinessDateTime(selected, '02:30', 'America/New_York')).toBeNull()
  })

  it('rejects malformed or out-of-range booking times', () => {
    const selected = new Date(2026, 11, 11, 12, 0, 0)

    expect(getBusinessDateTime(selected, '25:00', 'Africa/Lagos')).toBeNull()
    expect(getBusinessDateTime(selected, '9:30', 'Africa/Lagos')).toBeNull()
  })

  it('falls back safely for an invalid timezone', () => {
    const selected = new Date(2026, 11, 11, 12, 0, 0)
    const { start, end } = getBusinessDayBounds(selected, 'not/a-real-timezone')

    expect(start.toISOString()).toBe('2026-12-10T23:00:00.000Z')
    expect(end.toISOString()).toBe('2026-12-11T23:00:00.000Z')
  })
})
