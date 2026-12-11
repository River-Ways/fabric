import { afterAll, beforeAll, describe, expect, it } from 'vitest'
import { formatLocalBookingDate, getLocalBookingDayBounds } from '../../../src/lib/publicBookingDate'

const previousTimezone = process.env.TZ

beforeAll(() => {
  process.env.TZ = 'Africa/Lagos'
})

afterAll(() => {
  if (previousTimezone === undefined) delete process.env.TZ
  else process.env.TZ = previousTimezone
})

describe('public booking local date handling', () => {
  it('preserves the selected calendar date in the Nigeria timezone', () => {
    const selected = new Date(2026, 11, 11, 0, 0, 0, 0)

    expect(selected.toISOString()).toBe('2026-12-10T23:00:00.000Z')
    expect(formatLocalBookingDate(selected)).toBe('2026-12-11')
  })

  it('uses a half-open local-day interval across the UTC boundary', () => {
    const selected = new Date(2026, 11, 11, 12, 30, 0, 0)
    const { start, end } = getLocalBookingDayBounds(selected)

    expect(start.toISOString()).toBe('2026-12-10T23:00:00.000Z')
    expect(end.toISOString()).toBe('2026-12-11T23:00:00.000Z')
  })
})
