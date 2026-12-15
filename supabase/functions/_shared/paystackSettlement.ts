/** Pure normalization at the Paystack-verification to database-settlement boundary. */
export interface PaystackSettlementArguments {
  p_reference: string
  p_requested_amount_cents: number
  p_gross_amount_cents: number
  p_currency: string
  p_paid_at: string | null
  p_provider_metadata: Record<string, string | number | null>
}

export function buildVerifiedPaystackSettlementArgs(
  reference: string,
  verifiedData: Record<string, unknown>,
  source: 'webhook' | 'browser_return' | 'reconciliation' | 'external_reconciliation',
): PaystackSettlementArguments {
  if (typeof reference !== 'string' || !reference.trim() || reference.length > 200) {
    throw new Error('Invalid ledger reference')
  }
  if (verifiedData.status !== 'success' || verifiedData.reference !== reference) {
    throw new Error('Paystack verification did not confirm the requested reference')
  }
  const requested = verifiedData.requested_amount
  const gross = verifiedData.amount
  const requestedAmount = typeof requested === 'number' ? requested : NaN
  const chargedAmount = typeof gross === 'number' ? gross : NaN
  if (!Number.isSafeInteger(requestedAmount) || requestedAmount <= 0 ||
      !Number.isSafeInteger(chargedAmount) || chargedAmount < requestedAmount) {
    throw new Error('Invalid requested amount or provider charge')
  }
  const currency = verifiedData.currency
  if (typeof currency !== 'string' || !/^[A-Z]{3}$/.test(currency)) {
    throw new Error('Invalid provider currency')
  }
  const paidAt = verifiedData.paid_at
  if (paidAt != null && (typeof paidAt !== 'string' || !Number.isFinite(Date.parse(paidAt)))) {
    throw new Error('Invalid provider payment timestamp')
  }
  const fees = verifiedData.fees
  return {
    p_reference: reference,
    p_requested_amount_cents: requestedAmount,
    p_gross_amount_cents: chargedAmount,
    p_currency: currency,
    p_paid_at: typeof paidAt === 'string' ? paidAt : null,
    p_provider_metadata: {
      source,
      channel: typeof verifiedData.channel === 'string' ? verifiedData.channel : null,
      gateway_response: typeof verifiedData.gateway_response === 'string' ? verifiedData.gateway_response : null,
      fees: typeof fees === 'number' && Number.isFinite(fees) && fees >= 0 ? fees : null,
    },
  }
}
