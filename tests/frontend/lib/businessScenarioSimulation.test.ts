import { describe, expect, it } from 'vitest'
import { rehearseScenario, type ScenarioBaseline } from '../../../src/lib/businessScenarioSimulation'

const baseline: ScenarioBaseline = {
  revenueMinor: 10_000_000,
  grossProfitMinor: 4_000_000,
  marketingSpendMinor: 1_000_000,
  customers: 100,
  conversionRate: 0.2,
  averageOrderValueMinor: 100_000,
  salesCapacity: 10,
  monthlyPayrollMinor: 500_000,
}

describe('business scenario rehearsal', () => {
  it('rehearses a price change through customers and revenue', () => {
    const result = rehearseScenario('price_change', baseline, { priceChangePct: 10 })
    expect(result.engine).toBe('avenize-deterministic-rehearsal-v1')
    expect(result.projected.revenueMinor).toBeGreaterThan(0)
    expect(result.actors.some(a => a.actor === 'customer')).toBe(true)
    expect(result.causalChain.length).toBeGreaterThanOrEqual(3)
  })

  it('rehearses customer loss without inventing a recovery', () => {
    const result = rehearseScenario('customer_loss', baseline, { customerLossPct: 20 })
    expect(result.projected.customers).toBe(80)
    expect(result.projected.revenueMinor).toBe(8_000_000)
    expect(result.limitations).toContain('No external market data is introduced.')
  })

  it('rehearses hiring as both people cost and capacity change', () => {
    const result = rehearseScenario('headcount_change', baseline, {
      headcountChange: 2,
      averageSalaryMinor: 1_200_000,
    })
    expect(result.projected.monthlyPayrollMinor).toBe(700_000)
    expect(result.actors.map(a => a.actor)).toEqual(expect.arrayContaining(['people', 'finance', 'sales']))
  })

  it('clamps unsafe percentages instead of producing unbounded output', () => {
    const result = rehearseScenario('marketing_spend', baseline, { marketingSpendChangePct: 1000 })
    expect(result.projected.marketingSpendMinor).toBe(6_000_000)
    expect(Number.isFinite(result.projected.revenueMinor)).toBe(true)
  })
})
