import { describe, expect, it } from 'vitest'
import { buildVerifiedPaystackSettlementArgs } from '../../../supabase/functions/_shared/paystackSettlement'

const valid = {
  reference: 'AVZ-9876',
  status: 'success',
  amount: 11500,
  requested_amount: 10000,
  currency: 'NGN',
  paid_at: '2026-10-21T01:00:00.000Z',
  fees: 1500,
  channel: 'card',
  gateway_response: 'Successful',
}

describe('atomic Paystack settlement input boundary', () => {
  it('preserves the net ledger amount and separates the customer-paid fee', () => {
    const actual = buildVerifiedPaystackSettlementArgs('AVZ-9876', valid, 'webhook')
    expect(actual).toMatchObject({
      p_reference: 'AVZ-9876', p_requested_amount_cents: 10000,
      p_gross_amount_cents: 11500, p_currency: 'NGN',
      p_provider_metadata: { source: 'webhook', fees: 1500, channel: 'card' },
    })
  })

  it.each([
    { reference: 'OTHER' },
    { status: 'failed' },
    { status: 'pending' },
    { requested_amount: 0 },
    { requested_amount: -1 },
    { requested_amount: 10000.5 },
    { requested_amount: '10000' },
    { amount: 9999 },
    { amount: Number.MAX_SAFE_INTEGER + 1 },
    { currency: 'NG' },
    { currency: 'ngn' },
    { paid_at: 'not-a-date' },
  ])('rejects invalid provider evidence: %j', (change) => {
    expect(() => buildVerifiedPaystackSettlementArgs('AVZ-9876', { ...valid, ...change }, 'webhook')).toThrow()
  })

  it('requires an exact, bounded caller reference', () => {
    expect(() => buildVerifiedPaystackSettlementArgs('', valid, 'webhook')).toThrow()
    expect(() => buildVerifiedPaystackSettlementArgs('x'.repeat(201), valid, 'webhook')).toThrow()
  })

  it('does not let arbitrary provider data overwrite settlement metadata', () => {
    const actual = buildVerifiedPaystackSettlementArgs('AVZ-9876', {
      ...valid, payer_email: 'untrusted@example.com', base_amount_cents: 1,
    }, 'browser_return')
    expect(actual.p_provider_metadata).not.toHaveProperty('base_amount_cents')
    expect(actual.p_provider_metadata).not.toHaveProperty('payer_email')
    expect(actual.p_provider_metadata.source).toBe('browser_return')
  })

  it('allows provider timestamp and fee fields to be omitted', () => {
    const actual = buildVerifiedPaystackSettlementArgs('AVZ-9876', {
      ...valid, paid_at: null, fees: null, channel: null,
    }, 'reconciliation')
    expect(actual.p_paid_at).toBeNull()
    expect(actual.p_provider_metadata.fees).toBeNull()
  })
})
