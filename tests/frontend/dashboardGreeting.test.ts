import { describe, expect, it } from 'vitest'
import { getDashboardGreeting } from '../../src/lib/dashboardGreeting'

describe('dashboard greeting', () => {
  it('uses morning before noon', () => {
    expect(getDashboardGreeting(new Date(2026, 0, 1, 0))).toBe('Good morning')
    expect(getDashboardGreeting(new Date(2026, 0, 1, 11, 59))).toBe('Good morning')
  })

  it('uses afternoon from noon until before 5pm', () => {
    expect(getDashboardGreeting(new Date(2026, 0, 1, 12))).toBe('Good afternoon')
    expect(getDashboardGreeting(new Date(2026, 0, 1, 16, 59))).toBe('Good afternoon')
  })

  it('uses evening from 5pm onward', () => {
    expect(getDashboardGreeting(new Date(2026, 0, 1, 17))).toBe('Good evening')
    expect(getDashboardGreeting(new Date(2026, 0, 1, 23, 59))).toBe('Good evening')
  })
})
