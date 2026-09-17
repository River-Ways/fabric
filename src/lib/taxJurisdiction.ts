export type TaxSource = 'jurisdiction-configured' | 'billing-provider-required'

export type TaxPolicy = {
  countryCode: string
  taxName: string
  ratePercent: number | null
  source: TaxSource
  taxIncluded: boolean
}

const NIGERIA_VAT: TaxPolicy = {
  countryCode: 'NG',
  taxName: 'VAT',
  ratePercent: 7.5,
  source: 'jurisdiction-configured',
  taxIncluded: false,
}

export function normalizeCountryCode(countryCode: string): string {
  return countryCode.trim().toUpperCase()
}

/**
 * Only jurisdictions that Avenize has explicitly configured may receive a
 * local fallback rate. Unknown jurisdictions must be calculated by the
 * selected billing/tax provider; we never guess a tax rate globally.
 */
export function resolveTaxPolicy(countryCode: string): TaxPolicy {
  const normalized = normalizeCountryCode(countryCode)
  if (normalized === 'NG') return NIGERIA_VAT
  return {
    countryCode: normalized,
    taxName: 'Tax',
    ratePercent: null,
    source: 'billing-provider-required',
    taxIncluded: false,
  }
}

export function calculateTaxFromPolicy(amountMinor: number, policy: TaxPolicy): number | null {
  if (amountMinor < 0) throw new Error('Taxable amount cannot be negative')
  if (policy.taxIncluded) return 0
  if (policy.ratePercent === null) return null
  return Math.round(amountMinor * (policy.ratePercent / 100))
}

export function assertTaxProviderResolved(policy: TaxPolicy): asserts policy is TaxPolicy & { ratePercent: number } {
  if (policy.source === 'billing-provider-required' || policy.ratePercent === null) {
    throw new Error(`Tax calculation requires a billing provider for ${policy.countryCode}`)
  }
}
