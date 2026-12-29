import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  getSession: vi.fn(),
  isGa4Available: vi.fn(),
  trackMetaPurchase: vi.fn(),
  trackGaPurchase: vi.fn(),
  trackPaymentVerified: vi.fn(),
  trackSubscriptionStarted: vi.fn(),
  rememberPendingCheckout: vi.fn(),
  getStoredAttribution: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: mocks.getSession } },
}))
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => false } }))
vi.mock('../../../src/lib/attribution', () => ({ getStoredAttribution: mocks.getStoredAttribution }))
vi.mock('../../../src/lib/metaPixel', () => ({ trackPurchase: mocks.trackMetaPurchase }))
vi.mock('../../../src/lib/ga4', () => ({
  isGa4Available: mocks.isGa4Available,
  trackPurchase: mocks.trackGaPurchase,
  trackPaymentVerified: mocks.trackPaymentVerified,
  trackSubscriptionStarted: mocks.trackSubscriptionStarted,
}))
vi.mock('../../../src/lib/nativeCheckoutReturn', () => ({ rememberPendingCheckout: mocks.rememberPendingCheckout }))

import { checkoutProviderForCurrency, verifyPaymentReturn } from '../../../src/lib/payments'

describe('checkout provider routing', () => {
  it('keeps NGN on Paystack', () => {
    expect(checkoutProviderForCurrency('NGN')).toBe('paystack')
  })

  it('routes USD through the international Paddle rail', () => {
    expect(checkoutProviderForCurrency('USD')).toBe('paddle')
  })
})

describe('verified payment telemetry consent boundary', () => {
  const verified = {
    reference: 'avz_consent_late_001',
    status: 'success' as const,
    providerStatus: 'success',
    planCode: 'pro',
    billingCycle: 'monthly' as const,
    amountCents: 125000,
    currency: 'NGN',
    paidAt: '2026-12-29T12:00:00.000Z',
  }

  beforeEach(() => {
    mocks.getSession.mockResolvedValue({ data: { session: { access_token: 'test-session-token' } } })
    mocks.isGa4Available.mockReset()
    mocks.trackMetaPurchase.mockClear()
    mocks.trackGaPurchase.mockClear()
    mocks.trackPaymentVerified.mockClear()
    mocks.trackSubscriptionStarted.mockClear()
    mocks.getStoredAttribution.mockReturnValue(null)
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: true,
      json: async () => verified,
    }))
  })

  afterEach(() => {
    vi.unstubAllGlobals()
    vi.clearAllMocks()
  })

  it('does not consume GA4 dedupe before consent; emits once after consent on re-verification', async () => {
    mocks.isGa4Available.mockReturnValue(false)
    const first = await verifyPaymentReturn(verified.reference, 'paystack')

    expect(first?.status).toBe('success')
    expect(mocks.trackMetaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackGaPurchase).not.toHaveBeenCalled()
    expect(mocks.trackPaymentVerified).not.toHaveBeenCalled()

    mocks.isGa4Available.mockReturnValue(true)
    const second = await verifyPaymentReturn(verified.reference, 'paystack')

    expect(second?.status).toBe('success')
    expect(mocks.trackMetaPurchase).toHaveBeenCalledTimes(2)
    expect(mocks.trackGaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackPaymentVerified).toHaveBeenCalledTimes(1)
    expect(mocks.trackSubscriptionStarted).toHaveBeenCalledTimes(1)

    await verifyPaymentReturn(verified.reference, 'paystack')
    expect(mocks.trackGaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackPaymentVerified).toHaveBeenCalledTimes(1)
    expect(mocks.trackSubscriptionStarted).toHaveBeenCalledTimes(1)
  })

  it('does not emit revenue telemetry for a non-success verdict', async () => {
    vi.mocked(fetch).mockResolvedValue({
      ok: true,
      json: async () => ({ ...verified, reference: 'avz_pending_001', status: 'pending' }),
    } as Response)

    const result = await verifyPaymentReturn('avz_pending_001', 'paystack')
    expect(result?.status).toBe('pending')
    expect(mocks.trackMetaPurchase).not.toHaveBeenCalled()
    expect(mocks.trackGaPurchase).not.toHaveBeenCalled()
    expect(mocks.trackPaymentVerified).not.toHaveBeenCalled()
  })
})
