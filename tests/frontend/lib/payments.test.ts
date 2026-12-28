import { beforeEach, describe, expect, it, vi } from 'vitest'

const mocks = vi.hoisted(() => ({
  getSession: vi.fn(),
  trackMetaPurchase: vi.fn(),
  trackGaPurchase: vi.fn(),
  trackSubscriptionStarted: vi.fn(),
  trackPaymentVerified: vi.fn(),
  rememberPendingCheckout: vi.fn(),
}))

vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: mocks.getSession } },
}))
vi.mock('../../../src/lib/metaPixel', () => ({
  isMetaPixelEnabled: () => true,
  trackPurchase: mocks.trackMetaPurchase,
}))
vi.mock('../../../src/lib/ga4', () => ({
  trackPurchase: mocks.trackGaPurchase,
  trackSubscriptionStarted: mocks.trackSubscriptionStarted,
  trackPaymentVerified: mocks.trackPaymentVerified,
}))
vi.mock('../../../src/lib/attribution', () => ({ getStoredAttribution: () => null }))
vi.mock('../../../src/lib/nativeCheckoutReturn', () => ({
  rememberPendingCheckout: mocks.rememberPendingCheckout,
}))
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => false } }))

import { checkoutProviderForCurrency, verifyPaymentReturn } from '../../../src/lib/payments'

describe('checkout provider routing', () => {
  it('keeps NGN on Paystack', () => {
    expect(checkoutProviderForCurrency('NGN')).toBe('paystack')
  })

  it('routes USD through the international Paddle rail', () => {
    expect(checkoutProviderForCurrency('USD')).toBe('paddle')
  })
})

describe('payment purchase attribution consent retry', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.getSession.mockResolvedValue({ data: { session: { access_token: 'test-access-token' } } })
    mocks.trackMetaPurchase.mockReturnValueOnce(false).mockReturnValue(true)
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        reference: 'paystack-ref-1',
        status: 'success',
        providerStatus: 'success',
        planCode: 'starter',
        billingCycle: 'monthly',
        amountCents: 1500000,
        currency: 'NGN',
        paidAt: '2026-12-28T20:00:00.000Z',
      }),
    }))
  })

  it('re-verifies a successful payment after marketing consent without duplicating GA4', async () => {
    const first = await verifyPaymentReturn('paystack-ref-1', 'paystack')
    expect(first?.status).toBe('success')
    expect(mocks.trackMetaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackGaPurchase).toHaveBeenCalledTimes(1)
    expect(fetch).toHaveBeenCalledTimes(1)

    // Withdrawal must not discard the in-memory retry; a later explicit
    // re-grant in the same tab should still permit server-side verification.
    window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', {
      detail: { granted: false },
    }))
    window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', {
      detail: { granted: true },
    }))
    // Duplicate grant notifications must not launch concurrent verification.
    window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', {
      detail: { granted: true },
    }))

    await vi.waitFor(() => {
      expect(fetch).toHaveBeenCalledTimes(2)
      expect(mocks.trackMetaPurchase).toHaveBeenCalledTimes(2)
    })
    expect(mocks.trackGaPurchase).toHaveBeenCalledTimes(1)
    expect(mocks.trackPaymentVerified).toHaveBeenCalledTimes(1)
    expect(mocks.trackSubscriptionStarted).toHaveBeenCalledTimes(1)

    window.dispatchEvent(new CustomEvent('avenize:marketing-consent-changed', {
      detail: { granted: false },
    }))
  })
})
