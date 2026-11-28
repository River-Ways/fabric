import { beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  metaPurchase: vi.fn(),
  gaPurchase: vi.fn(),
  paymentVerified: vi.fn(),
  subscriptionStarted: vi.fn(),
  getSession: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: mocks.getSession } },
}))
vi.mock('../../../src/lib/metaPixel', () => ({ trackPurchase: mocks.metaPurchase }))
vi.mock('../../../src/lib/ga4', () => ({
  trackPurchase: mocks.gaPurchase,
  trackPaymentVerified: mocks.paymentVerified,
  trackSubscriptionStarted: mocks.subscriptionStarted,
}))
vi.mock('../../../src/lib/attribution', () => ({ getStoredAttribution: () => null }))
vi.mock('../../../src/lib/nativeCheckoutReturn', () => ({ rememberPendingCheckout: vi.fn() }))
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => false } }))

const verifiedPayment = {
  reference: 'paystack_ref_1',
  status: 'success',
  providerStatus: 'success',
  planCode: 'starter',
  billingCycle: 'monthly',
  amountCents: 1500000,
  currency: 'NGN',
  paidAt: '2026-11-28T10:00:00.000Z',
}

describe('verified payment conversion consent retry', () => {
  beforeEach(() => {
    vi.resetModules()
    vi.clearAllMocks()
    mocks.getSession.mockResolvedValue({ data: { session: { access_token: 'test-access-token' } } })
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: true,
      json: async () => verifiedPayment,
    }))
  })

  it('retries Meta Purchase on a later verified poll while keeping GA4 verification events deduplicated', async () => {
    const { verifyPaymentReturn } = await import('../../../src/lib/payments')

    // First verification can happen before marketing consent; Meta Pixel
    // safely no-ops without consuming its own dedupe key.
    await verifyPaymentReturn(verifiedPayment.reference)
    // A later poll after consent is granted must reach Meta Pixel again.
    await verifyPaymentReturn(verifiedPayment.reference)

    expect(mocks.metaPurchase).toHaveBeenCalledTimes(2)
    expect(mocks.metaPurchase).toHaveBeenLastCalledWith(15000, 'NGN', verifiedPayment.reference)
    expect(mocks.gaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.paymentVerified).toHaveBeenCalledTimes(1)
    expect(mocks.subscriptionStarted).toHaveBeenCalledTimes(1)
  })
})
