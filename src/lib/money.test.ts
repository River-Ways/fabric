import { describe, expect, it } from 'vitest'
import { parseFiniteMoneyAmount } from './money'

describe('parseFiniteMoneyAmount', () => {
  it('accepts finite numeric values and numeric strings', () => {
    expect(parseFiniteMoneyAmount(1200)).toBe(1200)
    expect(parseFiniteMoneyAmount('1200')).toBe(1200)
    expect(parseFiniteMoneyAmount('1,200.50')).toBe(1200.5)
    expect(parseFiniteMoneyAmount('-.5')).toBe(-0.5)
  })

  it('rejects empty, malformed, currency-decorated and non-finite values', () => {
    expect(parseFiniteMoneyAmount('')).toBeNull()
    expect(parseFiniteMoneyAmount('   ')).toBeNull()
    expect(parseFiniteMoneyAmount('₦1,200')).toBeNull()
    expect(parseFiniteMoneyAmount('12abc')).toBeNull()
    expect(parseFiniteMoneyAmount(Number.NaN)).toBeNull()
    expect(parseFiniteMoneyAmount(Number.POSITIVE_INFINITY)).toBeNull()
    expect(parseFiniteMoneyAmount(null)).toBeNull()
    expect(parseFiniteMoneyAmount(undefined)).toBeNull()
  })
})
