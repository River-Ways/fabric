export interface ExchangeRateValidityInput {
  effective_from: string
  effective_to?: string | null
  rate: number | string | null
}

/**
 * Matches the database RPC's effective-date and positive-rate contract.
 * Dates are ISO calendar dates; UTC is used to align with PostgreSQL CURRENT_DATE.
 */
export function isEffectiveExchangeRate(
  rate: ExchangeRateValidityInput,
  asOf = new Date().toISOString().slice(0, 10),
): boolean {
  const numericRate = Number(rate.rate)
  return Boolean(
    rate.effective_from &&
    rate.effective_from <= asOf &&
    (!rate.effective_to || rate.effective_to >= asOf) &&
    Number.isFinite(numericRate) &&
    numericRate > 0
  )
}
