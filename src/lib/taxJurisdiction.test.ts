import { describe, expect, it } from 'vitest'
import { calculateTaxFromPolicy, resolveTaxPolicy } from './taxJurisdiction'
import { calculateRegionalTotal } from './regionalPricing'


describe('tax jurisdiction policy', () => {
  it('uses Nigeria VAT at 7.5%', () => {
    const policy = resolveTaxPolicy('ng')
    expect(policy.taxName).toBe('VAT')
    expect(policy.ratePercent).toBe(7.5)
    expect(calculateTaxFromPolicy(100000, policy)).toBe(7500)
  })

  it('requires a billing provider for unconfigured jurisdictions', () => {
    const policy = resolveTaxPolicy('GB')
    expect(policy.ratePercent).toBeNull()
    expect(policy.source).toBe('billing-provider-required')
    expect(calculateTaxFromPolicy(100000, policy)).toBeNull()
    expect(() => calculateRegionalTotal({
      planId: 'starter',
      countryCode: 'GB',
      currency: 'GBP',
      interval: 'monthly',
      amountMinor: 100000,
      taxIncluded: false,
      paymentMethods: ['paddle'],
      marketTier: 'premium',
    })).toThrow(/billing provider/i)
  })

  it('does not add a hidden amount to regional totals', () => {
    expect(calculateRegionalTotal({
      planId: 'starter',
      countryCode: 'NG',
      currency: 'NGN',
      interval: 'monthly',
      amountMinor: 200000,
      taxIncluded: false,
      taxRate: 7.5,
      paymentMethods: ['paystack'],
      marketTier: 'emerging',
    })).toBe(215000)
  })
})
