import { describe, expect, it } from 'vitest'
import { getCrmSalesMetrics, getRecentCrmDeals, type CrmSalesDeal } from '../../../src/lib/crmSalesMetrics'

const deal = (overrides: Partial<CrmSalesDeal> = {}): CrmSalesDeal => ({
  id: 'deal-1',
  title: 'Website redesign',
  contact_name: 'Ada',
  stage: 'active',
  value: 1000,
  probability: 50,
  created_at: '2026-11-20T10:00:00.000Z',
  ...overrides,
})

describe('CRM sales metrics', () => {
  it('calculates open, weighted, won and closed metrics from real deal rows', () => {
    const metrics = getCrmSalesMetrics([
      deal({ value: 1000, probability: 50 }),
      deal({ id: 'deal-2', stage: 'proposal', value: 2000, probability: 75 }),
      deal({ id: 'deal-3', stage: 'won', value: 500 }),
      deal({ id: 'deal-4', stage: 'lost', value: 300 }),
    ])

    expect(metrics.openPipeline).toBe(3000)
    expect(metrics.weightedPipeline).toBe(2000)
    expect(metrics.wonRevenue).toBe(500)
    expect(metrics.openCount).toBe(2)
    expect(metrics.closedCount).toBe(2)
    expect(metrics.winRate).toBe(50)
  })

  it('does not invent a win rate before a deal is closed', () => {
    expect(getCrmSalesMetrics([deal()]).winRate).toBeNull()
  })

  it('clamps probability and treats missing monetary values as zero', () => {
    const metrics = getCrmSalesMetrics([
      deal({ probability: 140, value: 100 }),
      deal({ id: 'deal-2', probability: -10, value: null }),
    ])
    expect(metrics.weightedPipeline).toBe(100)
  })

  it('returns the most recently created deals and ignores invalid dates', () => {
    const recent = getRecentCrmDeals([
      deal({ id: 'older', created_at: '2026-11-01T10:00:00.000Z' }),
      deal({ id: 'newer', created_at: '2026-11-25T10:00:00.000Z' }),
      deal({ id: 'invalid', created_at: 'not-a-date' }),
    ])
    expect(recent.map(item => item.id)).toEqual(['newer', 'older'])
  })
})
