import { describe, expect, it } from 'vitest'
import { formatMonthYear } from '../../../src/lib/format'

describe('formatMonthYear', () => {
  it('formats a month and year using the active locale', () => {
    expect(formatMonthYear(new Date(2026, 0, 15))).toContain('2026')
  })

  it('returns a safe placeholder for invalid dates', () => {
    expect(formatMonthYear('not-a-date')).toBe('—')
  })
})
