import { assertTaxProviderResolved, calculateTaxFromPolicy, resolveTaxPolicy } from './taxJurisdiction'

export type BillingInterval = 'monthly' | 'annual'

export type RegionalPrice = {
  planId: string
  countryCode: string
  currency: string
  interval: BillingInterval
  amountMinor: number
  taxIncluded: boolean
  taxRate?: number | null
  paymentMethods: string[]
  marketTier: 'emerging' | 'growth' | 'premium'
}

export function calculateRegionalTotal(price: RegionalPrice) {
  if (price.taxIncluded) return price.amountMinor

  if (price.taxRate !== undefined && price.taxRate !== null) {
    return Math.round(price.amountMinor * (1 + price.taxRate / 100))
  }

  const policy = resolveTaxPolicy(price.countryCode)
  assertTaxProviderResolved(policy)
  const taxMinor = calculateTaxFromPolicy(price.amountMinor, policy) ?? 0
  return price.amountMinor + taxMinor
}

export function selectRegionalPrice(prices: RegionalPrice[], countryCode: string, currency?: string, interval: BillingInterval = 'monthly') {
  return prices.find((price) => price.countryCode === countryCode && price.interval === interval && (!currency || price.currency === currency))
    ?? prices.find((price) => price.countryCode === countryCode && price.interval === interval)
}

/** Prevents accidental underpricing by requiring an explicit market tier for every regional price. */
export function validateRegionalPrice(price: RegionalPrice) {
  if (price.amountMinor <= 0) throw new Error('Regional price must be greater than zero')
  if (!price.planId || !price.countryCode || !price.currency) throw new Error('Plan, country and currency are required')
  if (!['emerging', 'growth', 'premium'].includes(price.marketTier)) throw new Error('A market tier is required')
  if (price.taxRate !== undefined && price.taxRate !== null && (price.taxRate < 0 || price.taxRate > 100)) throw new Error('Tax rate must be between 0 and 100')
  return true
}
