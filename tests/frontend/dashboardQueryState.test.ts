import { describe, expect, it } from 'vitest'
import { getDashboardQueryFailures, getDashboardUnavailableModules, indexDashboardQueryResults } from '../../src/lib/dashboardQueryState'

describe('dashboard query result integrity', () => {
  it('keeps conditional query results aligned with their source labels', () => {
    const labels = ['tasks', 'staff', 'CRM deals', 'leads', 'requests', 'quotes', 'orders']
    const results = ['task rows', 'staff rows', 'deal rows', 'lead rows', 'request rows', 'quote rows', 'order rows']
    const indexed = indexDashboardQueryResults(results, labels)

    expect(indexed.tasks).toBe('task rows')
    expect(indexed.staff).toBe('staff rows')
    expect(indexed['CRM deals']).toBe('deal rows')
    expect(indexed.quotes).toBe('quote rows')
    expect(indexed.finance).toBeUndefined()
  })

  it('does not shift CRM data into finance when finance is not enabled', () => {
    const labels = ['tasks', 'staff', 'CRM deals', 'leads', 'requests', 'quotes', 'orders']
    const results = [{ data: [] }, { data: [] }, { data: [{ value: 500 }] }, { data: [{ id: 'lead-1' }] }, { data: [] }, { data: [] }, { data: [] }]
    const indexed = indexDashboardQueryResults(results, labels)

    expect(indexed.finance).toBeUndefined()
    expect(indexed['CRM deals']?.data).toEqual([{ value: 500 }])
    expect(indexed.leads?.data).toEqual([{ id: 'lead-1' }])
  })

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
