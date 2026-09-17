import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

describe('ga4 funnel telemetry', () => {
  const originalGtag = window.gtag

  beforeEach(() => {
    vi.resetModules()
    window.gtag = vi.fn()
  })

  afterEach(() => {
    window.gtag = originalGtag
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

    const calls = vi.mocked(window.gtag).mock.calls
    expect(JSON.stringify(calls)).not.toMatch(/@|name|phone/i)
  })

  it('keeps checkout and purchase events parameterized for attribution', async () => {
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
})
