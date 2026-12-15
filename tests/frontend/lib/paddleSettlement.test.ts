import { describe, expect, it } from 'vitest'
import { buildPaddleSettlementArgs } from '../../../supabase/functions/_shared/paddleSettlement'

const validLedger = {
  kind: 'subscription_checkout', business_id: 'business-1',
  plan_code: 'team', billing_cycle: 'monthly', currency: 'USD',
  metadata: {
    expected_price_cents: 10000, paddle_price_id: 'pri_test_month',
    internal_reference: 'avz_paddle_test_reference',
  },
}
const valid = {
  id: 'txn_test_paid', status: 'completed', currency_code: 'USD',
  custom_data: {
    business_id: 'business-1', plan_code: 'team', billing_cycle: 'monthly',
    source: 'avenize_subscription_checkout', provider: 'paddle',
    internal_reference: 'avz_paddle_test_reference',
  },
  details: { totals: { subtotal: '10000', discount: '0', tax: '750', total: '10750', grand_total: '10750', credit: '0', credit_to_balance: '0' } },
  items: [{ quantity: 1, price: { id: 'pri_test_month', billing_cycle: { interval: 'month', frequency: 1 } } }],
  customer_id: 'ctm_test', subscription_id: 'sub_test',
  billing_period: { ends_at: '2026-11-21T09:00:00Z' },
}

describe('Paddle signed-transaction settlement boundary', () => {
  it('binds a completed transaction to immutable price, business, plan and amount', () => {
    const args = buildPaddleSettlementArgs(valid, validLedger, 'txn_test_paid', '2026-10-21T09:00:00Z')
    expect(args).toMatchObject({
      p_transaction_id: 'txn_test_paid', p_price_id: 'pri_test_month',
      p_subtotal_cents: 10000, p_discount_cents: 0, p_tax_cents: 750,
      p_total_cents: 10750, p_customer_id: 'ctm_test', p_subscription_id: 'sub_test',
    })
  })

  it.each([
    { id: 'txn_another' }, { status: 'paid' }, { status: 'billed' },
    { currency_code: 'EUR' }, { items: [] },
    { items: [{ quantity: 2, price: { id: 'pri_test_month', billing_cycle: { interval: 'month', frequency: 1 } } }] },
    { items: [{ quantity: 1, price: { id: 'pri_other', billing_cycle: { interval: 'month', frequency: 1 } } }] },
    { items: [{ quantity: 1, price: { id: 'pri_test_month', billing_cycle: { interval: 'year', frequency: 1 } } }] },
    { details: { totals: { subtotal: '10000', discount: '1000', tax: '750', total: '9750' } } },
    { details: { totals: { subtotal: '9999', discount: '0', tax: '750', total: '10749' } } },
    { details: { totals: { subtotal: '10000', discount: '0', tax: '750', total: '10749' } } },
    { details: { totals: { subtotal: '10000.5', discount: '0', tax: '750', total: '10750' } } },
    { details: { totals: { subtotal: '10000', discount: '0', tax: '-1', total: '9999' } } },
  ])('rejects provider-state or pricing discrepancy: %j', (change) => {
    expect(buildPaddleSettlementArgs({ ...valid, ...change }, validLedger, 'txn_test_paid', null)).toBeNull()
  })

  it.each([
    { business_id: 'other-business' },
    { plan_code: 'scale' },
    { billing_cycle: 'yearly' },
    { provider: 'paystack' },
    { source: 'external' },
    { internal_reference: 'someone_else_checkout' },
  ])('rejects ownership or checkout metadata tampering: %j', (change) => {
    expect(buildPaddleSettlementArgs({
      ...valid, custom_data: { ...valid.custom_data, ...change },
    }, validLedger, 'txn_test_paid', null)).toBeNull()
  })
  it.each([
    { credit: '50' },
    { credit_to_balance: '1' },
    { grand_total: '10000' },
    { grand_total: null },
  ])('rejects credit-adjusted or ambiguous provider totals: %j', (change) => {
    expect(buildPaddleSettlementArgs({
      ...valid, details: { totals: { ...valid.details.totals, ...change } },
    }, validLedger, 'txn_test_paid', null)).toBeNull()
  })

  it('supports a tax-inclusive total without counting VAT twice', () => {
    const args = buildPaddleSettlementArgs({
      ...valid, details: { totals: {
        ...valid.details.totals, tax: '750', total: '10000', grand_total: '10000',
      } },
    }, validLedger, 'txn_test_paid', null)
    expect(args?.p_total_cents).toBe(10000)
  })

  it('rejects non-monthly billing frequency when the plan says monthly', () => {
    expect(buildPaddleSettlementArgs({
      ...valid, items: [{ quantity: 1, price: {
        id: 'pri_test_month', billing_cycle: { interval: 'month', frequency: 3 },
      } }],
    }, validLedger, 'txn_test_paid', null)).toBeNull()
  })

  it('rejects a missing server-priced checkout contract', () => {
    expect(buildPaddleSettlementArgs(valid, {
      ...validLedger, metadata: { paddle_price_id: 'pri_test_month' },
    }, 'txn_test_paid', null)).toBeNull()
  })
  it('cannot use a reference for a different checkout or plan', () => {
    expect(buildPaddleSettlementArgs(valid, { ...validLedger, plan_code: 'starter' }, 'txn_test_paid', null)).toBeNull()
    expect(buildPaddleSettlementArgs(valid, validLedger, 'txn_other', null)).toBeNull()
  })
})
