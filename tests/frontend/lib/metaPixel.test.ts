import { describe, it, expect, vi, afterEach } from 'vitest'

// Meta Pixel contract (go/no-go item 8):
//  - no VITE_META_PIXEL_ID -> complete no-op (no fbq, no script injection)
//  - with an ID -> standard bootstrap (init + events through window.fbq)
//  - Purchase fires ONCE per Paystack reference (sessionStorage dedupe) and
//    only from the server-verified path (call-site contract)

async function loadModule() {
  vi.resetModules()
  return await import('../../../src/lib/metaPixel')
}

function cleanup() {
  vi.unstubAllEnvs()
  // @ts-expect-error test cleanup
  delete window.fbq
  // @ts-expect-error test cleanup
  delete window._fbq
  window.sessionStorage.clear()
  window.localStorage.clear()
  document.head.querySelectorAll('script[src*="fbevents"]').forEach((s) => s.remove())
}

afterEach(cleanup)

describe('metaPixel gating', () => {
  it('is a complete no-op without VITE_META_PIXEL_ID', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '')
    const mod = await loadModule()
    expect(mod.isMetaPixelEnabled()).toBe(false)
    mod.trackPageView()
    mod.trackViewContent('pricing')
    mod.trackInitiateCheckout(15000, 'NGN')
    mod.trackPurchase(15000, 'NGN', 'avz_x')
    expect(window.fbq).toBeUndefined()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('does not bootstrap before marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    const mod = await loadModule()
    mod.trackPageView()
    expect(window.fbq).toBeUndefined()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('bootstraps fbq and fires PageView after marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    window.history.replaceState({}, '', '/pricing')
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    expect(mod.isMetaPixelEnabled()).toBe(true)
    mod.trackPageView()
    expect(fbq).toHaveBeenCalledWith('init', 'px_123')
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)
    expect(document.head.querySelector('script[src*="fbevents"]')).not.toBeNull()
  })

  it('ViewContent and InitiateCheckout carry the funnel payload', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackViewContent('pricing')
    mod.trackInitiateCheckout(15000, 'NGN')
    expect(fbq).toHaveBeenCalledWith('track', 'ViewContent', { content_name: 'pricing' })
    expect(fbq).toHaveBeenCalledWith('track', 'InitiateCheckout', { value: 15000, currency: 'NGN' })
  })
})

describe('Purchase consent boundary', () => {
  it('does not consume the dedupe key before consent, then tracks once after opt-in', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    expect(mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')).toBe(false)
    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(0)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    mod.setMarketingConsent(true)
    expect(mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')).toBe(true)

    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(1)
  })

  it('does not consume the dedupe key when Pixel initialization fails after the consent check', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    // The initial eligibility check sees consent; the final check sees
    // withdrawal. sessionStorage is read between those two checks.
    const consentGetItem = vi.spyOn(Storage.prototype, 'getItem')
      .mockImplementation(function (this: Storage, key: string) {
        if (this === window.localStorage && key === 'cookie_consent') {
          consentGetItem.mockRestore()
          return JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false })
        }
        return null
      })
    // The first read is granted; the mocked storage boundary withdraws
    // consent before the final eligibility check.
    consentGetItem.mockImplementationOnce(function (this: Storage, key: string) {
      if (this === window.localStorage && key === 'cookie_consent') {
        return JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false })
      }
      return null
    }).mockImplementationOnce(function (this: Storage, key: string) {
      if (this === window.localStorage && key === 'cookie_consent') {
        return JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false })
      }
      return null
    })
    expect(mod.trackPurchase(15000, 'NGN', 'avz_ref_init_retry')).toBe(false)
    consentGetItem.mockRestore()
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_init_retry')).toBeNull()
    expect(fbq.mock.calls.filter((call) => call[0] === 'track' && call[1] === 'Purchase')).toHaveLength(0)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    mod.setMarketingConsent(true)
    expect(mod.trackPurchase(15000, 'NGN', 'avz_ref_init_retry')).toBe(true)
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_init_retry')).toBe('1')
    expect(fbq.mock.calls.filter((call) => call[0] === 'track' && call[1] === 'Purchase')).toHaveLength(1)
  })
})

describe('Purchase dedupe (fires once per verified payment)', () => {
  it('fires once per reference even when verification re-polls', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    const purchases = fbq.mock.calls.filter((c) => c[1] === 'Purchase')
    expect(purchases).toHaveLength(1)
    expect(purchases[0]).toEqual(['track', 'Purchase', { value: 15000, currency: 'NGN' }])
  })

  it('different references each fire (two real payments are two purchases)', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(48000, 'NGN', 'avz_ref_2')
    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(2)
  })
})

describe('Meta Pixel consent transitions', () => {
  it('grants only after opt-in, revokes on withdrawal, and grants again on re-consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    expect(fbq).toHaveBeenCalledWith('consent', 'revoke')
    expect(fbq).toHaveBeenCalledWith('init', 'px_123')
    expect(fbq).toHaveBeenCalledWith('consent', 'grant')
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)

    fbq.mockClear()
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: false }))
    mod.setMarketingConsent(false)
    mod.trackViewContent('pricing')
    expect(fbq).toHaveBeenCalledWith('consent', 'revoke')
    expect(fbq.mock.calls.some((call) => call[0] === 'track')).toBe(false)

    fbq.mockClear()
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    mod.setMarketingConsent(true)
    expect(fbq).toHaveBeenCalledWith('consent', 'grant')
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)
  })



  it('never emits PageView events from authenticated workspace routes', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/app/finance')
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    mod.trackPageView()

    expect(fbq.mock.calls.some((call) => call[0] === 'track' && call[1] === 'PageView')).toBe(false)
  })

  it('uses the Meta loader queue and discards unsent events when consent is withdrawn', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    const fbq = window.fbq as NonNullable<Window['fbq']>
    expect(fbq.queue?.some((call) => Array.isArray(call) && call[0] === 'track' && call[1] === 'PageView')).toBe(true)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: false }))
    mod.setMarketingConsent(false)
    expect(fbq.queue).toEqual([['consent', 'revoke']])
  })

  it('does not double-count the current page when consent and the route both request PageView', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    mod.trackPageView()
    expect(fbq.mock.calls.filter((call) => call[0] === 'track' && call[1] === 'PageView')).toHaveLength(1)

    window.history.pushState({}, '', '/signup')
    mod.trackPageView()
    expect(fbq.mock.calls.filter((call) => call[0] === 'track' && call[1] === 'PageView')).toHaveLength(2)
  })
})
