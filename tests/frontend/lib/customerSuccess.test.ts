import { describe, expect, it } from 'vitest'
import { countOverdueFollowUps, daysUntilRenewal, getUpcomingRenewals } from '../../../src/lib/customerSuccess'

const now = Date.parse('2026-11-19T12:00:00Z')

describe('customer success lifecycle helpers', () => {
  it('returns active renewals in the next 45 days in date order', () => {
    const accounts = [
      { id: 'later', renewal_date: '2026-12-20', lifecycle_stage: 'renewal' },
      { id: 'past', renewal_date: '2026-11-18', lifecycle_stage: 'renewal' },
      { id: 'today', renewal_date: '2026-11-19', lifecycle_stage: 'renewal' },
      { id: 'soon', renewal_date: '2026-11-25', lifecycle_stage: 'adopted' },
      { id: 'churned', renewal_date: '2026-11-22', lifecycle_stage: 'churned' },
      { id: 'far', renewal_date: '2027-01-10', lifecycle_stage: 'renewal' },
      { id: 'invalid', renewal_date: 'not-a-date', lifecycle_stage: 'renewal' },
    ]

    expect(getUpcomingRenewals(accounts, now).map(account => account.id)).toEqual(['today', 'soon', 'later'])
  })

  it('counts only valid overdue follow-ups', () => {
    expect(countOverdueFollowUps([
      { next_touch_at: '2026-11-19T11:00:00Z' },
      { next_touch_at: '2026-11-19T13:00:00Z' },
      { next_touch_at: null },
      { next_touch_at: 'invalid' },
    ], now)).toBe(1)
  })

  it('reports days until renewal without returning negative values', () => {
    expect(daysUntilRenewal('2026-11-19', now)).toBe(0)
    expect(daysUntilRenewal('2026-11-25', now)).toBe(6)
    expect(daysUntilRenewal('2026-11-18', now)).toBe(0)
    expect(daysUntilRenewal('invalid', now)).toBeNull()
  })
})
