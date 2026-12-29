import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

describe('ga4 funnel telemetry', () => {
  const originalGtag = window.gtag

  beforeEach(() => {
    vi.resetModules()
    localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    window.gtag = vi.fn()
  })

  afterEach(() => {
    window.gtag = originalGtag
    localStorage.clear()
    vi.restoreAllMocks()
  })

  it('does not queue events before analytics consent, even when the gtag stub exists', async () => {
    localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    const mod = await import('../../../src/lib/ga4')

    expect(mod.isGa4Available()).toBe(false)
    mod.trackPaymentVerified({ transactionId: 'ref_preconsent', provider: 'paystack' })

    expect(window.gtag).not.toHaveBeenCalled()
  })

  it('stops emitting immediately when analytics consent is withdrawn', async () => {
    const mod = await import('../../../src/lib/ga4')
    mod.trackSignupStarted()
    expect(window.gtag).toHaveBeenCalledTimes(1)

    vi.mocked(window.gtag).mockClear()
    localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    expect(mod.isGa4Available()).toBe(false)
    mod.trackSignupStarted()
    mod.trackPurchase({ transactionId: 'ref_after_withdrawal', value: 1, currency: 'NGN' })

    expect(window.gtag).not.toHaveBeenCalled()
  })

  it('targets the connected Avenize Marketing GA4 web stream', async () => {
    const mod = await import('../../../src/lib/ga4')
    expect(mod.MEASUREMENT_ID).toBe('G-2P8RL1T60E')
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
