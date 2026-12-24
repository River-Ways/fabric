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
  const metaWindow = window as Window & { __avenizeMetaPixelConsentListener?: EventListener }
  if (metaWindow.__avenizeMetaPixelConsentListener) window.removeEventListener('avenize:consent-updated', metaWindow.__avenizeMetaPixelConsentListener)
  delete metaWindow.__avenizeMetaPixelConsentListener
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
    window.history.replaceState({}, '', '/upgrade?plan=starter&billing=monthly&currency=NGN')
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

  it('resumes PageView when marketing consent is granted after the page has loaded', async () => {
    window.history.replaceState({}, '', '/signup')
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackPageView()
    expect(fbq).not.toHaveBeenCalled()

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    window.dispatchEvent(new CustomEvent('avenize:consent-updated'))
    expect(fbq).toHaveBeenCalledWith('init', 'px_123')
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)

    window.dispatchEvent(new CustomEvent('avenize:consent-updated'))
    expect(fbq.mock.calls.filter((call) => call[1] === 'PageView')).toHaveLength(1)
  })

  it('bootstraps fbq and fires PageView after marketing consent', async () => {
    window.history.replaceState({}, '', '/pricing')
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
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

  it('does not send PageView from token-bearing or query-bearing URLs', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.history.replaceState({}, '', '/join/invite-token-which-must-not-leak')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackPageView()
    expect(fbq).not.toHaveBeenCalled()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()

    window.history.replaceState({}, '', '/pricing?email=private%40example.com')
    mod.trackPageView()
    expect(fbq).not.toHaveBeenCalled()
  })

  it('allows only the approved pricing and checkout query parameters', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.history.replaceState({}, '', '/pricing?currency=USD')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()
    mod.trackPageView()
    expect(fbq).toHaveBeenCalledWith('init', 'px_123')
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)

    cleanup()
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.history.replaceState({}, '', '/upgrade?plan=starter&billing=yearly&currency=NGN')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const checkoutFbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = checkoutFbq
    const checkoutMod = await loadModule()
    checkoutMod.trackInitiateCheckout(15000, 'NGN')
    expect(checkoutFbq).toHaveBeenCalledWith('track', 'InitiateCheckout', { value: 15000, currency: 'NGN' })
  })

  it('ViewContent and InitiateCheckout carry the funnel payload', async () => {
    window.history.replaceState({}, '', '/pricing')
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
  it('does not consume the dedupe key before marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    window.history.replaceState({}, '', '/app/subscription?reference=avz_ref_consent&provider=paystack')
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_consent')).toBeNull()
    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(0)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')

    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(1)
  })
})

describe('Purchase dedupe (fires once per verified payment)', () => {
  it('fires once per reference even when verification re-polls', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    window.history.replaceState({}, '', '/app/subscription?reference=avz_ref_1&provider=paystack')
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    expect(window.location.search).toBe('')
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
    window.history.replaceState({}, '', '/app/subscription?reference=avz_ref_1&provider=paystack')
    const mod = await loadModule()
    mod.trackPurchase(15000, 'NGN', 'avz_ref_1')
    mod.trackPurchase(48000, 'NGN', 'avz_ref_2')
    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(2)
  })
})
