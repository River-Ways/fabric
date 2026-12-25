import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  getSession: vi.fn(),
  trackMetaPurchase: vi.fn(),
  trackGaPurchase: vi.fn(),
  trackPaymentVerified: vi.fn(),
  trackSubscriptionStarted: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: mocks.getSession } },
}))
vi.mock('../../../src/lib/metaPixel', () => ({
  trackPurchase: mocks.trackMetaPurchase,
}))
vi.mock('../../../src/lib/ga4', () => ({
  trackPurchase: mocks.trackGaPurchase,
  trackPaymentVerified: mocks.trackPaymentVerified,
  trackSubscriptionStarted: mocks.trackSubscriptionStarted,
}))

import { checkoutProviderForCurrency, verifyPaymentReturn } from '../../../src/lib/payments'

function paymentVerdict(overrides: Record<string, unknown> = {}) {
  return {
    reference: 'avz_payment_consent_retry',
    status: 'success',
    providerStatus: 'success',
    planCode: 'team',
    billingCycle: 'monthly',
    amountCents: 1_500_000,
    currency: 'NGN',
    paidAt: '2026-12-25T09:00:00.000Z',
    ...overrides,
  }
}

beforeEach(() => {
  vi.clearAllMocks()
  mocks.getSession.mockResolvedValue({ data: { session: { access_token: 'test-session-token' } } })
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('checkout provider routing', () => {
  it('keeps NGN on Paystack', () => {
    expect(checkoutProviderForCurrency('NGN')).toBe('paystack')
  })

  it('routes USD through the international Paddle rail', () => {
    expect(checkoutProviderForCurrency('USD')).toBe('paddle')
  })
})

describe('verified payment conversion events', () => {
  it('retries Meta Purchase after a later consent grant while keeping GA4 settlement events once per page', async () => {
    const verdict = paymentVerdict()
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: true,
      json: async () => verdict,
    }))

    await verifyPaymentReturn(verdict.reference)
    await verifyPaymentReturn(verdict.reference)

    // Meta Pixel performs its own consent-aware and session-persistent dedupe.
    // Rechecking the verified return gives it another chance after consent.
    expect(mocks.trackMetaPurchase).toHaveBeenCalledTimes(2)
    expect(mocks.trackMetaPurchase).toHaveBeenLastCalledWith(15_000, 'NGN', verdict.reference)

    // The GA4 payment chain remains deduplicated in this page session.
    expect(mocks.trackGaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackPaymentVerified).toHaveBeenCalledTimes(1)
    expect(mocks.trackSubscriptionStarted).toHaveBeenCalledTimes(1)
  })

  it('does not emit purchase or settlement events for pending or failed verdicts', async () => {
    const verdict = paymentVerdict({ status: 'pending' })
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: true,
      json: async () => verdict,
    }))

    await verifyPaymentReturn(verdict.reference)

    expect(mocks.trackMetaPurchase).not.toHaveBeenCalled()
    expect(mocks.trackGaPurchase).not.toHaveBeenCalled()
    expect(mocks.trackPaymentVerified).not.toHaveBeenCalled()
    expect(mocks.trackSubscriptionStarted).not.toHaveBeenCalled()
  })
})
