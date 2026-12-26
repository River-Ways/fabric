/**
 * Ads Gate F-02 — durable conversion identity, from the browser's side.
 *
 * The guarantee lives server-side (unique (provider, reference)), so what these
 * tests pin is the browser contract: emit only when THIS call was the one that
 * claimed the identity. Every scenario the specification lists is covered here
 * as browser behaviour; the database half is in
 * tests/database/31_conversion_identity.sql (written, not run — the migration is
 * prepared but deliberately unapplied).
 */
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { readFileSync } from 'node:fs'

const metaPurchase = vi.fn()
const gaPurchase = vi.fn()

vi.mock('../../../src/lib/metaPixel', () => ({ trackPurchase: (...a: unknown[]) => metaPurchase(...a) }))
vi.mock('../../../src/lib/ga4', () => ({
  trackPurchase: (...a: unknown[]) => gaPurchase(...a),
  trackPaymentVerified: () => undefined,
  trackSubscriptionStarted: () => undefined,
}))
vi.mock('../../../src/lib/supabase', () => ({
  supabase: { auth: { getSession: async () => ({ data: { session: { access_token: 'test-token' } } }) } },
}))
vi.mock('../../../src/lib/attribution', () => ({ getStoredAttribution: () => null }))
vi.mock('../../../src/lib/nativeCheckoutReturn', () => ({ rememberPendingCheckout: () => undefined }))
vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => false } }))

const VALUE = 1_612_500

function verdictFor(reference: string, conversion: Record<string, unknown> | undefined) {
  return {
    reference,
    status: 'success',
    providerStatus: 'success',
    planCode: 'starter',
    billingCycle: 'monthly',
    amountCents: VALUE,
    currency: 'NGN',
    paidAt: '2026-12-25T12:00:00.000Z',
    ...(conversion ? { conversion } : {}),
  }
}

const claimed = { eligible: true, reasons: [], valueCents: VALUE, currency: 'NGN', claim: 'claimed' }
const alreadyClaimed = {
  eligible: false,
  reasons: ['already_reported'],
  valueCents: null,
  currency: null,
  claim: 'already_claimed',
}

function stubOnce(body: unknown) {
  vi.stubGlobal('fetch', async () =>
    new Response(JSON.stringify(body), { status: 200, headers: { 'Content-Type': 'application/json' } }),
  )
}

/** A server that answers each call from a queue, simulating real identity state. */
function stubSequence(bodies: unknown[]) {
  let i = 0
  vi.stubGlobal('fetch', async () => {
    const body = bodies[Math.min(i, bodies.length - 1)]
    i += 1
    return new Response(JSON.stringify(body), { status: 200, headers: { 'Content-Type': 'application/json' } })
  })
}

async function verify(reference: string, provider: 'paystack' | 'paddle' = 'paystack') {
  const { verifyPaymentReturn } = await import('../../../src/lib/payments')
  return verifyPaymentReturn(reference, provider)
}

function emits() {
  return metaPurchase.mock.calls.length + gaPurchase.mock.calls.length
}

beforeEach(() => {
  metaPurchase.mockClear()
  gaPurchase.mockClear()
  vi.resetModules()
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('F-02 (a) same reference, same provider', () => {
  it('reports once even when verify runs repeatedly', async () => {
    stubSequence([verdictFor('avz_a', claimed), verdictFor('avz_a', alreadyClaimed)])

    await verify('avz_a')
    await verify('avz_a')

    expect(metaPurchase).toHaveBeenCalledTimes(1)
    expect(gaPurchase).toHaveBeenCalledTimes(1)
    expect(emits()).toBe(2) // one Meta + one GA4 = one purchase
  })
})

describe('F-02 (b) second browser tab', () => {
  it('stays silent in the tab that did not win the claim', async () => {
    // Tab 1 claimed and reported.
    stubOnce(verdictFor('avz_b', claimed))
    await verify('avz_b')
    expect(emits()).toBe(2)

    // Tab 2 is a fresh module instance with empty in-memory state — the exact
    // condition the old session-scoped dedupe could not survive.
    vi.resetModules()
    metaPurchase.mockClear()
    gaPurchase.mockClear()
    stubOnce(verdictFor('avz_b', alreadyClaimed))

    await verify('avz_b')

    expect(emits()).toBe(0)
  })
})

describe('F-02 (c) reload with cleared browser storage', () => {
  it('does not depend on browser storage to decide', async () => {
    // Structural: the decision must come from the server's claim, so the module
    // may not consult sessionStorage/localStorage for dedupe.
    const source = readFileSync('src/lib/payments.ts', 'utf8')
    expect(source).not.toMatch(/sessionStorage/)
    expect(source).not.toMatch(/localStorage/)
  })

  it('stays silent after a reload when the identity is already spent', async () => {
    vi.resetModules()
    stubOnce(verdictFor('avz_c', alreadyClaimed))

    await verify('avz_c')

    expect(emits()).toBe(0)
  })
})

describe('F-02 (d) concurrent requests', () => {
  it('reports exactly once when two verifications race', async () => {
    // The server serialises on the unique index: one caller is told claimed,
    // the other already_claimed.
    stubSequence([verdictFor('avz_d', claimed), verdictFor('avz_d', alreadyClaimed)])

    await Promise.all([verify('avz_d'), verify('avz_d')])

    expect(metaPurchase).toHaveBeenCalledTimes(1)
    expect(gaPurchase).toHaveBeenCalledTimes(1)
  })
})

describe('F-02 (e) duplicate webhook delivery', () => {
  it('the webhook path never claims a conversion identity', () => {
    // A webhook has no browser. If it claimed, the identity would be spent and
    // the real browser could never report. Duplicate webhooks are therefore
    // neutral for conversions, and this asserts that stays true.
    const source = readFileSync('supabase/functions/paystack-webhook/index.ts', 'utf8')
    expect(source).not.toMatch(/claim_purchase_conversion/)
    expect(source).not.toMatch(/conversion_claims/)
  })

  it('a duplicate webhook does not cause a second report', async () => {
    stubSequence([verdictFor('avz_e', claimed), verdictFor('avz_e', alreadyClaimed)])

    await verify('avz_e')
    await verify('avz_e')

    expect(metaPurchase).toHaveBeenCalledTimes(1)
  })
})

describe('F-02 (f) different references', () => {
  it('reports each purchase separately', async () => {
    stubSequence([verdictFor('avz_f1', claimed), verdictFor('avz_f2', claimed)])

    await verify('avz_f1')
    await verify('avz_f2')

    expect(metaPurchase).toHaveBeenCalledTimes(2)
    expect(metaPurchase.mock.calls[0][2]).toBe('avz_f1')
    expect(metaPurchase.mock.calls[1][2]).toBe('avz_f2')
  })
})

describe('F-02 (g) different providers', () => {
  it('keeps references distinct per provider on the client', async () => {
    // Same reference string, two providers. Today Paddle returns no conversion
    // verdict (F-12), so only the Paystack one reports — but the client must not
    // suppress the Paystack one because it saw the same string.
    stubSequence([verdictFor('avz_g', claimed), verdictFor('avz_g', undefined)])

    await verify('avz_g', 'paystack')
    await verify('avz_g', 'paddle')

    expect(metaPurchase).toHaveBeenCalledTimes(1)
    expect(metaPurchase.mock.calls[0][2]).toBe('avz_g')
  })
})

describe('F-02 (h) failed conversion followed by a legitimate retry', () => {
  it('does not consume the identity on a block, then converts on the retry', async () => {
    const blocked = {
      eligible: false,
      reasons: ['entitlement_missing'],
      valueCents: null,
      currency: null,
      claim: 'not_attempted',
    }
    stubSequence([verdictFor('avz_h', blocked), verdictFor('avz_h', claimed)])

    await verify('avz_h')
    expect(emits()).toBe(0) // blocked: nothing reported, identity untouched

    await verify('avz_h')
    expect(metaPurchase).toHaveBeenCalledTimes(1) // retry converts
  })
})

describe('F-02 — fail-closed claim states', () => {
  it.each([
    ['claim_unavailable', { eligible: true, reasons: ['claim_unavailable'], valueCents: null, currency: null, claim: 'unavailable' }],
    ['not_attempted', { eligible: true, reasons: [], valueCents: VALUE, currency: 'NGN', claim: 'not_attempted' }],
    ['claim field absent', { eligible: true, reasons: [], valueCents: VALUE, currency: 'NGN' }],
  ])('stays silent when the claim is %s', async (_label, conversion) => {
    stubOnce(verdictFor('avz_x', conversion as Record<string, unknown>))

    await verify('avz_x')

    expect(emits()).toBe(0)
  })
})
