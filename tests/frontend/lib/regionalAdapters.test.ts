import { describe, expect, it } from 'vitest'
import {
  getRegionalAdapters,
  isProductionReady,
  REGIONAL_ADAPTERS,
} from '../../../src/lib/finance/regionalAdapters'

describe('regional finance adapter readiness registry', () => {
  it('does not advertise roadmap adapters as production-ready', () => {
    expect(REGIONAL_ADAPTERS.length).toBeGreaterThanOrEqual(3)
    expect(REGIONAL_ADAPTERS.every((adapter) => adapter.readiness === 'planned')).toBe(true)
    expect(REGIONAL_ADAPTERS.every((adapter) => !isProductionReady(adapter))).toBe(true)
  })

  it('filters adapters by jurisdiction without changing global catalog', () => {
    expect(getRegionalAdapters('ng').map((adapter) => adapter.id)).toEqual(['ng-nrs-einvoicing'])
    expect(getRegionalAdapters(' GB ').map((adapter) => adapter.id)).toEqual(['gb-hmrc-vat-mtd'])
    expect(getRegionalAdapters('XX')).toEqual([])
    expect(getRegionalAdapters()).toHaveLength(REGIONAL_ADAPTERS.length)
  })

  it('distinguishes VAT reporting from e-invoice submission', () => {
    const hmrc = getRegionalAdapters('GB')[0]
    expect(hmrc?.capabilities).toEqual(['tax-reporting'])
    expect(hmrc && isProductionReady(hmrc)).toBe(false)
  })
})
