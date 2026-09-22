import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

describe('ga4 funnel telemetry', () => {
  const originalGtag = window.gtag

  beforeEach(() => {
    vi.resetModules()
    window.gtag = vi.fn()
    localStorage.clear()
  })

  afterEach(() => {
    window.gtag = originalGtag
    vi.restoreAllMocks()
  })

  /** Grant analytics consent — events are suppressed until the visitor does. */
  async function withConsent() {
    const consent = await import('../../../src/lib/consent')
    consent.writeConsent({ ...consent.DENY_ALL, analytics: true })
    vi.mocked(window.gtag).mockClear()
  }

  it('emits nothing before analytics consent is granted', async () => {
    // Consent Mode already blocks storage, but not sending the payload at all
    // is the stronger guarantee an unconsented visitor produces no analytics.
    const mod = await import('../../../src/lib/ga4')
    mod.trackSignupStarted()
    mod.trackBusinessCreated()
    mod.trackPurchase({ transactionId: 'ref_x', value: 10, currency: 'USD' })
    expect(window.gtag).not.toHaveBeenCalled()
  })

  it('emits signup and business milestones without PII', async () => {
    const mod = await import('../../../src/lib/ga4')
    await withConsent()

    mod.trackSignupStarted()
    mod.trackSignUp('google')
    mod.trackBusinessCreated()
    mod.trackOnboardingComplete()
    mod.trackWorkspaceActivated('crm')

    expect(window.gtag).toHaveBeenNthCalledWith(1, 'event', 'signup_started', {})
    expect(window.gtag).toHaveBeenNthCalledWith(2, 'event', 'sign_up', { method: 'google' })
    expect(window.gtag).toHaveBeenNthCalledWith(3, 'event', 'business_created', {})
    expect(window.gtag).toHaveBeenNthCalledWith(4, 'event', 'onboarding_complete', {})
    expect(window.gtag).toHaveBeenNthCalledWith(5, 'event', 'workspace_activated', { module: 'crm' })

    expect(JSON.stringify(vi.mocked(window.gtag).mock.calls)).not.toMatch(/@|name|phone/i)
  })

  it('keeps checkout and purchase events parameterized', async () => {
    const mod = await import('../../../src/lib/ga4')
    await withConsent()

    mod.trackCheckoutStarted({ plan: 'pro', billingCycle: 'yearly', value: 3210, currency: 'USD' })
    mod.trackPurchase({
      transactionId: 'ref_123',
      value: 3210,
      currency: 'USD',
      plan: 'pro',
      billingCycle: 'yearly',
    })

    expect(window.gtag).toHaveBeenNthCalledWith(1, 'event', 'begin_checkout', expect.objectContaining({
      value: 3210,
      currency: 'USD',
      billing_cycle: 'yearly',
    }))
    expect(window.gtag).toHaveBeenNthCalledWith(2, 'event', 'purchase', {
      transaction_id: 'ref_123',
      value: 3210,
      currency: 'USD',
      items: [{ item_id: 'pro', item_name: 'pro', item_category: 'subscription', quantity: 1 }],
      billing_cycle: 'yearly',
    })
  })
})
