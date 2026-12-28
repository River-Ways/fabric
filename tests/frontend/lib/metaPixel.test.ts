import { describe, it, expect, vi, afterEach } from 'vitest'

async function loadModule() {
  vi.resetModules()
  return await import('../../../src/lib/metaPixel')
}

function layer(): unknown[] {
  const win = window as Window & { dataLayer?: unknown[] }
  win.dataLayer = win.dataLayer || []
  return win.dataLayer
}

function cleanup() {
  vi.unstubAllEnvs()
  window.sessionStorage.clear()
  window.localStorage.clear()
  delete (window as Window & { dataLayer?: unknown[] }).dataLayer
  document.head.querySelectorAll('script[src*="fbevents"]').forEach((s) => s.remove())
}

afterEach(cleanup)

describe('Meta Pixel GTM bridge', () => {
  it('is a complete no-op without VITE_META_PIXEL_ID', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '')
    const mod = await loadModule()
    expect(mod.isMetaPixelEnabled()).toBe(false)
    mod.setMarketingConsent(true)
    mod.trackPageView()
    mod.trackViewContent('pricing')
    mod.trackInitiateCheckout(15000, 'NGN')
    mod.trackPurchase(15000, 'NGN', 'avz_x')
    expect((window as Window & { dataLayer?: unknown[] }).dataLayer).toBeUndefined()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('does not emit Meta events before marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    const mod = await loadModule()
    mod.trackPageView()
    mod.trackViewContent('pricing')
    expect(layer()).toEqual([])
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('does not emit Meta events for analytics-only consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false }))
    const mod = await loadModule()
    mod.setMarketingConsent(false)
    mod.trackPageView()
    mod.trackViewContent('pricing')
    expect(layer().filter((item) => (item as { event?: string }).event === 'avenizeMetaEvent')).toHaveLength(0)
  })

  it('publishes consent then PageView through dataLayer after marketing opt-in', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()
    mod.setMarketingConsent(true)

    expect(layer()).toEqual([
      { event: 'avenizeMetaConsentUpdate', avenizeMarketingConsent: true, metaPixelId: '1406504881658302' },
      {
        event: 'avenizeMetaEvent',
        avenizeMarketingConsent: true,
        metaPixelId: '1406504881658302',
        metaEventName: 'PageView',
        metaEventParams: {},
      },
    ])
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('maps Meta standard events and their parameters to dataLayer', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    const mod = await loadModule()
    mod.trackViewContent('pricing')
    mod.trackInitiateCheckout(15000, 'NGN')
    mod.trackStartOnboarding()
    mod.trackPreSignupComplete('retail', '2-5', 'first_sale')

    const events = layer() as Array<Record<string, unknown>>
    expect(events.map((event) => event.metaEventName)).toEqual([
      'ViewContent', 'InitiateCheckout', 'StartOnboarding', 'PreSignupComplete',
    ])
    expect(events[0].metaEventParams).toEqual({ content_name: 'pricing' })
    expect(events[1].metaEventParams).toEqual({ value: 15000, currency: 'NGN' })
    expect(events[3].metaEventParams).toEqual({ industry: 'retail', team_size: '2-5', first_win: 'first_sale' })
  })
})

describe('Meta Pixel consent transitions', () => {
  it('publishes withdrawal and blocks subsequent marketing events', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()
    mod.setMarketingConsent(true)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: false }))
    mod.setMarketingConsent(false)
    mod.trackViewContent('pricing')

    const events = layer() as Array<Record<string, unknown>>
    expect(events.filter((event) => event.event === 'avenizeMetaConsentUpdate').at(-1))
      .toEqual({ event: 'avenizeMetaConsentUpdate', avenizeMarketingConsent: false, metaPixelId: '1406504881658302' })
    expect(events.filter((event) => event.event === 'avenizeMetaEvent')).toHaveLength(1)
  })

  it('never emits PageView events from authenticated workspace routes', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/app/finance')
    const mod = await loadModule()
    mod.setMarketingConsent(true)
    mod.trackPageView()
    expect(layer().filter((item) => (item as { metaEventName?: string }).metaEventName === 'PageView')).toHaveLength(0)
  })

  it('deduplicates PageView by route but permits a new route', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()
    mod.setMarketingConsent(true)
    mod.trackPageView()
    window.history.pushState({}, '', '/signup')
    mod.trackPageView()
    expect(layer().filter((item) => (item as { metaEventName?: string }).metaEventName === 'PageView')).toHaveLength(2)
  })
})

describe('Purchase dedupe', () => {
  it('does not consume a purchase dedupe key before marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: false }))
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')
    expect(layer().filter((item) => (item as { metaEventName?: string }).metaEventName === 'Purchase')).toHaveLength(1)
  })

  it('fires once per verified payment reference and allows distinct references', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '1406504881658302')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(48000, 'NGN', 'avz_ref_2')
    const purchases = layer().filter((item) => (item as { metaEventName?: string }).metaEventName === 'Purchase')
    expect(purchases).toHaveLength(2)
    expect((purchases[0] as { metaEventParams: unknown }).metaEventParams).toEqual({ value: 15000, currency: 'NGN' })
  })
})
