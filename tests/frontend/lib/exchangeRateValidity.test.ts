import { describe, expect, it } from 'vitest'
import { isEffectiveExchangeRate } from '../../../src/lib/exchangeRateValidity'

describe('exchange rate validity', () => {
  const today = '2026-10-13'

  it('accepts a positive rate effective today', () => {
    expect(isEffectiveExchangeRate({ effective_from: today, effective_to: null, rate: 1500 }, today)).toBe(true)
  })

  it('accepts the inclusive final effective date', () => {
    expect(isEffectiveExchangeRate({ effective_from: '2026-10-01', effective_to: today, rate: '1.25' }, today)).toBe(true)
  })

  it('rejects a future-dated rate', () => {
    expect(isEffectiveExchangeRate({ effective_from: '2026-10-14', rate: 1500 }, today)).toBe(false)
  })

  it('rejects an expired rate', () => {
    expect(isEffectiveExchangeRate({ effective_from: '2026-09-01', effective_to: '2026-10-12', rate: 1500 }, today)).toBe(false)
  })

  it('rejects zero, negative, null, and non-finite rates', () => {
    for (const rate of [0, -1, null, Number.NaN, Number.POSITIVE_INFINITY]) {
      expect(isEffectiveExchangeRate({ effective_from: '2026-10-01', rate }, today)).toBe(false)
    }
  })

  it('rejects a missing effective start date', () => {
    expect(isEffectiveExchangeRate({ effective_from: '', rate: 1500 }, today)).toBe(false)
  })
})
