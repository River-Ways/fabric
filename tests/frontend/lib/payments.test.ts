import { describe, expect, it } from 'vitest'
import { checkoutProviderForCurrency } from '../../../src/lib/payments'

describe('checkout provider routing', () => {
  it('keeps NGN on Paystack', () => {
    expect(checkoutProviderForCurrency('NGN')).toBe('paystack')
  })

  it('routes USD through the international Paddle rail', () => {
    expect(checkoutProviderForCurrency('USD')).toBe('paddle')
  })
})
