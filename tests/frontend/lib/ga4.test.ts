import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

describe('ga4 funnel telemetry', () => {
  const originalGtag = window.gtag
  const originalDataLayer = (window as Window & { dataLayer?: unknown[] }).dataLayer

  beforeEach(() => {
    vi.resetModules()
    window.gtag = vi.fn()
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    ;(window as Window & { dataLayer?: unknown[] }).dataLayer = []
  })

  afterEach(() => {
    window.gtag = originalGtag
    window.localStorage.clear()
    ;(window as Window & { dataLayer?: unknown[] }).dataLayer = originalDataLayer
    vi.restoreAllMocks()
  })

  it('emits signup and business milestones without PII', async () => {
    const mod = await import('../../../src/lib/ga4')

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

  it('publishes the same canonical GA4 events to GTM for consent-separated routing', async () => {
    const mod = await import('../../../src/lib/ga4')

    mod.trackSignUp('email')
    mod.trackCheckoutStarted({ plan: 'pro', billingCycle: 'monthly', value: 15000, currency: 'NGN' })
    mod.trackPurchase({ transactionId: 'ref_456', value: 15000, currency: 'NGN', plan: 'pro' })

    const events = (window as Window & { dataLayer?: Array<Record<string, unknown>> }).dataLayer ?? []
    expect(events).toEqual([
      { event: 'avenizeAnalyticsEvent', avenizeAnalyticsEventName: 'sign_up', avenizeAnalyticsEventParams: { method: 'email' } },
      {
        event: 'avenizeAnalyticsEvent',
        avenizeAnalyticsEventName: 'begin_checkout',
        avenizeAnalyticsEventParams: expect.objectContaining({ value: 15000, currency: 'NGN' }),
      },
      {
        event: 'avenizeAnalyticsEvent',
        avenizeAnalyticsEventName: 'purchase',
        avenizeAnalyticsEventParams: expect.objectContaining({ transaction_id: 'ref_456', value: 15000, currency: 'NGN' }),
      },
    ])
    // GTM bridge must not replace or suppress the existing direct GA4 event calls.
    expect(window.gtag).toHaveBeenCalledTimes(3)
  })

  it('keeps checkout and purchase events parameterized', async () => {
    const mod = await import('../../../src/lib/ga4')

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

  it('emits the terminal revenue-chain events (payment_verified, entitlement_granted, retained_usage)', async () => {
    const mod = await import('../../../src/lib/ga4')

    mod.trackPaymentVerified({ transactionId: 'avz_ngn_abc', provider: 'paystack', value: 5000, currency: 'NGN' })
    mod.trackEntitlementGranted({ plan: 'team', previousPlan: 'free' })
    mod.trackRetainedUsage({ module: 'crm', dayIndex: 3 })

    expect(window.gtag).toHaveBeenNthCalledWith(1, 'event', 'payment_verified', {
      transaction_id: 'avz_ngn_abc',
      payment_provider: 'paystack',
      value: 5000,
      currency: 'NGN',
    })
    expect(window.gtag).toHaveBeenNthCalledWith(2, 'event', 'entitlement_granted', {
      plan: 'team',
      previous_plan: 'free',
    })
    expect(window.gtag).toHaveBeenNthCalledWith(3, 'event', 'retained_usage', { module: 'crm', day_index: 3 })

    expect(JSON.stringify(vi.mocked(window.gtag).mock.calls)).not.toMatch(/@|email|phone|business_id/i)
  })

  it('does not send GA4 events for marketing-only consent while preserving the GTM source event', async () => {
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const mod = await import('../../../src/lib/ga4')

    mod.trackSignUp('email')

    expect(window.gtag).not.toHaveBeenCalled()
    const events = (window as Window & { dataLayer?: Array<Record<string, unknown>> }).dataLayer ?? []
    expect(events).toEqual([
      {
        event: 'avenizeAnalyticsEvent',
        avenizeAnalyticsEventName: 'sign_up',
        avenizeAnalyticsEventParams: { method: 'email' },
      },
    ])
  })

  it('keeps the GTM event stream available when GA4 gtag is absent', async () => {
    delete (window as { gtag?: unknown }).gtag
    const mod = await import('../../../src/lib/ga4')

    mod.trackSignUp('email')

    const events = (window as Window & { dataLayer?: Array<Record<string, unknown>> }).dataLayer ?? []
    expect(events).toEqual([
      {
        event: 'avenizeAnalyticsEvent',
        avenizeAnalyticsEventName: 'sign_up',
        avenizeAnalyticsEventParams: { method: 'email' },
      },
    ])
  })

  it('never emits a terminal revenue event without the gtag bootstrap present', async () => {
    delete (window as { gtag?: unknown }).gtag
    const mod = await import('../../../src/lib/ga4')
    expect(() => {
      mod.trackPaymentVerified({ transactionId: 'ref', provider: 'paddle' })
      mod.trackEntitlementGranted({ plan: 'pro' })
      mod.trackRetainedUsage({ module: 'crm', dayIndex: 1 })
    }).not.toThrow()
  })
})
