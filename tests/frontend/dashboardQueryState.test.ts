import { describe, expect, it } from 'vitest'
import { getDashboardQueryFailures, getDashboardUnavailableModules } from '../../src/lib/dashboardQueryState'

describe('dashboard query result integrity', () => {
  it('returns no failures when all Supabase sources succeed', () => {
    expect(getDashboardQueryFailures([{ data: [] }, { data: [] }], ['tasks', 'staff'])).toEqual([])
  })

  it('identifies resolved Supabase errors instead of treating missing data as zero', () => {
    expect(getDashboardQueryFailures(
      [{ data: [] }, { data: null, error: { message: 'permission denied' } }, { data: null, error: new Error('unavailable') }],
      ['tasks', 'staff', 'finance'],
    )).toEqual(['staff', 'finance'])
  })

  it('labels an unexpected result without a matching source name safely', () => {
    expect(getDashboardQueryFailures([{ error: true }], [])).toEqual(['source 1'])
  })

  it('maps optional query failures to only the affected modules', () => {
    expect(getDashboardUnavailableModules(['finance', 'quotes', 'inventory'])).toEqual(['finance', 'crm', 'inventory'])
  })

  it('does not mark healthy modules unavailable when unrelated sources fail', () => {
    expect(getDashboardUnavailableModules(['projects'])).toEqual(['projects'])
  })
})
