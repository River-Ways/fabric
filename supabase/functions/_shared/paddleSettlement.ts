/** Validate a signed Paddle transaction against our immutable checkout ledger.
 * Only transaction.completed may be forwarded to the service-role settlement RPC.
 * Reject promotion credits/discounts until a separately audited pricing policy exists.
 */
type RecordObject = Record<string, unknown>
const record = (value: unknown): RecordObject | null =>
  value && typeof value === 'object' && !Array.isArray(value) ? value as RecordObject : null

const cents = (value: unknown): number | null => {
  if (typeof value !== 'string' && typeof value !== 'number') return null
  const text = String(value)
  if (!/^(0|[1-9][0-9]{0,9})$/.test(text)) return null
  const n = Number(text)
  return Number.isSafeInteger(n) && n <= 2147483647 ? n : null
}
const date = (value: unknown): string | null =>
  typeof value === 'string' && Number.isFinite(Date.parse(value)) ? value : null

export function buildPaddleSettlementArgs(
  transaction: RecordObject,
  ledger: RecordObject,
  reference: string,
  occurredAt: unknown,
) {
  const items = Array.isArray(transaction.items) ? transaction.items : []
  const item = record(items[0])
  const price = record(item?.price)
  const cycle = record(price?.billing_cycle)
  const details = record(transaction.details)
  const totals = record(details?.totals)
  const custom = record(transaction.custom_data)
  const metadata = record(ledger.metadata)
  const subtotal = cents(totals?.subtotal)
  const discount = cents(totals?.discount)
  const tax = cents(totals?.tax)
  const total = cents(totals?.total)
  const grandTotal = cents(totals?.grand_total)
  const credit = cents(totals?.credit)
  const creditToBalance = cents(totals?.credit_to_balance)
  const priceId = price?.id
  const checkoutExpected = cents(metadata?.expected_price_cents)
  const billingCycle = cycle?.interval === 'year' ? 'yearly'
    : cycle?.interval === 'month' ? 'monthly' : null
  const currency = transaction.currency_code
  if (
    transaction.status !== 'completed' || transaction.id !== reference ||
    !reference || reference.length > 200 || items.length !== 1 ||
    item?.quantity !== 1 || cycle?.frequency !== 1 || typeof priceId !== 'string' ||
    typeof custom?.business_id !== 'string' ||
    !['starter','team','business','pro','scale'].includes(String(ledger.plan_code)) ||
    ledger.kind !== 'subscription_checkout' || ledger.currency !== 'USD' ||
    currency !== 'USD' || billingCycle !== ledger.billing_cycle ||
    custom.business_id !== ledger.business_id ||
    custom.plan_code !== ledger.plan_code ||
    custom.billing_cycle !== ledger.billing_cycle ||
    custom.provider !== 'paddle' || custom.source !== 'avenize_subscription_checkout' ||
    typeof metadata?.internal_reference !== 'string' ||
    !metadata.internal_reference.startsWith('avz_paddle_') ||
    metadata.internal_reference !== custom.internal_reference ||
    typeof metadata.paddle_price_id !== 'string' ||
    metadata.paddle_price_id !== priceId ||
    subtotal === null || subtotal <= 0 || subtotal !== checkoutExpected ||
    discount !== 0 || credit !== 0 || creditToBalance !== 0 ||
    tax === null || total === null || total <= 0 || grandTotal !== total ||
    !(subtotal + tax === total || subtotal === total)
  ) return null

  const period = record(transaction.billing_period)
  return {
    p_transaction_id: reference,
    p_price_id: priceId,
    p_subtotal_cents: subtotal,
    p_discount_cents: discount,
    p_tax_cents: tax,
    p_total_cents: total,
    p_paid_at: date(occurredAt),
    p_subscription_id: typeof transaction.subscription_id === 'string' ? transaction.subscription_id : null,
    p_customer_id: typeof transaction.customer_id === 'string' ? transaction.customer_id : null,
    p_next_billing_at: date(period?.ends_at),
  }
}
