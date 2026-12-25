/**
 * Ads Gate — the BROWSER must obey the server's conversion verdict.
 *
 * F-01 regression: `verifyPaymentReturn` used to emit `purchase` whenever the
 * payment verdict said `success`. These tests make the browser silent unless the
 * server explicitly returned `conversion.eligible === true`, and make the
 * server-supplied value authoritative so the client cannot influence it.
 */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'

const metaPurchase = vi.fn()
const gaPurchase = vi.fn()
const gaPaymentVerified = vi.fn()
const gaSubscriptionStarted = vi.fn()

vi.mock('../../../src/lib/metaPixel', () => ({ trackPurchase: (...a: unknown[]) => metaPurchase(...a) }))
vi.mock('../../../src/lib/ga4', () => ({
  trackPurchase: (...a: unknown[]) => gaPurchase(...a),
  trackPaymentVerified: (...a: unknown[]) => gaPaymentVerified(...a),
  trackSubscriptionStarted: (...a: unknown[]) => gaSubscriptionStarted(...a),
}))
vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: async () => ({ data: { session: { access_token: 'test-token' } } }) } },
}))
vi.mock('../../../src/lib/attribution', () => ({ getStoredAttribution: () => null }))
vi.mock('../../../src/lib/nativeCheckoutReturn', () => ({ rememberPendingCheckout: () => undefined }))
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => false } }))

/** Minimal payment verdict, as the edge function returns it. */
function paymentVerdict(extra: Record<string, unknown> = {}) {
  return {
    reference: 'avz_ngn_abc123',
    status: 'success',
    providerStatus: 'success',
    planCode: 'starter',
    billingCycle: 'monthly',
    amountCents: 1_612_500,
    currency: 'NGN',
    paidAt: '2026-12-25T12:00:00.000Z',
    ...extra,
  }
}

function stubServer(body: unknown) {
  vi.stubGlobal('fetch', async () =>
    new Response(JSON.stringify(body), { status: 200, headers: { 'Content-Type': 'application/json' } }),
  )
}

async function verify() {
  const { verifyPaymentReturn } = await import('../../../src/lib/payments')
  return verifyPaymentReturn('avz_ngn_abc123', 'paystack')
}

function purchases() {
  return metaPurchase.mock.calls.length + gaPurchase.mock.calls.length
}

beforeEach(() => {
  metaPurchase.mockClear()
  gaPurchase.mockClear()
  gaPaymentVerified.mockClear()
  gaSubscriptionStarted.mockClear()
  vi.resetModules()
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('conversion gating — payment success alone is not enough', () => {
  it('stays silent when the server returns no conversion verdict (fail closed)', async () => {
    stubServer(paymentVerdict())

    const verdict = await verify()

    expect(verdict?.status).toBe('success')
    expect(purchases()).toBe(0)
  })

  it('stays silent when the server says the conversion is not eligible', async () => {
    stubServer(
      paymentVerdict({
        conversion: {
          eligible: false,
          reasons: ['entitlement_missing', 'subscription_missing'],
          valueCents: null,
          currency: null,
        },
      }),
    )

    await verify()

    expect(metaPurchase).not.toHaveBeenCalled()
    expect(gaPurchase).not.toHaveBeenCalled()
  })

  it('stays silent when the verdict is not success even if conversion says eligible', async () => {
    stubServer(
      paymentVerdict({
        status: 'pending',
        providerStatus: 'ongoing',
        conversion: { eligible: true, reasons: [], valueCents: 1_612_500, currency: 'NGN', claim: 'claimed' },
      }),
    )

    await verify()

    expect(purchases()).toBe(0)
  })
})

describe('conversion gating — approved path', () => {
  it('emits once when the server declares the conversion eligible', async () => {
    stubServer(
      paymentVerdict({
        conversion: { eligible: true, reasons: [], valueCents: 1_612_500, currency: 'NGN', claim: 'claimed' },
      }),
    )

    await verify()

    expect(metaPurchase).toHaveBeenCalledTimes(1)
    expect(gaPurchase).toHaveBeenCalledTimes(1)
    expect(metaPurchase).toHaveBeenCalledWith(16_125, 'NGN', 'avz_ngn_abc123')
  })

  it('reports the server-supplied value, never a conflicting local amount', async () => {
    stubServer(
      paymentVerdict({
        amountCents: 999,
        conversion: { eligible: true, reasons: [], valueCents: 1_612_500, currency: 'NGN', claim: 'claimed' },
      }),
    )

    await verify()

    expect(metaPurchase).toHaveBeenCalledWith(16_125, 'NGN', 'avz_ngn_abc123')
    expect(gaPurchase.mock.calls[0][0]).toMatchObject({ value: 16_125, currency: 'NGN' })
  })

  it('does not convert twice for the same reference in one session', async () => {
    stubServer(
      paymentVerdict({
        conversion: { eligible: true, reasons: [], valueCents: 1_612_500, currency: 'NGN', claim: 'claimed' },
      }),
    )

    await verify()
    await verify()

    expect(purchases()).toBe(2)
    expect(metaPurchase).toHaveBeenCalledTimes(1)
    expect(gaPurchase).toHaveBeenCalledTimes(1)
  })
})
