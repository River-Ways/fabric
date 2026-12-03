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
  window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: { marketing: false } }))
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
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_x')).toBeNull()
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

  it('flushes queued init and PageView calls through the vendor callMethod dispatcher', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const mod = await loadModule()

    // Do not pre-seed window.fbq: exercise the real bootstrap stub.
    mod.trackPageView()
    const script = document.head.querySelector<HTMLScriptElement>('script[src*="fbevents"]')
    expect(script).not.toBeNull()
    expect(window.fbq).toBeTypeOf('function')
    expect(window.fbq?.push).toBe(window.fbq)

    const dispatched: unknown[][] = []
    window.fbq!.callMethod = (...args: unknown[]) => dispatched.push(args)
    script!.dispatchEvent(new Event('load'))

    expect(dispatched).toEqual([
      ['init', 'px_123'],
      ['track', 'PageView', undefined],
    ])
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
  it('flushes a server-verified purchase when marketing consent is granted later', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_late_consent')
    expect(fbq).not.toHaveBeenCalled()
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_late_consent')).toBeNull()

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: { marketing: true } }))

    expect(fbq).toHaveBeenCalledWith('track', 'Purchase', { value: 15000, currency: 'NGN' })
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_late_consent')).toBe('1')
  })

  it('discards pending purchases when marketing consent is denied', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_denied')
    window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: { marketing: false } }))
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: { marketing: true } }))

    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(0)
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_denied')).toBeNull()
  })

  it('does not consume the dedupe key before consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_consent')).toBeNull()
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    window.dispatchEvent(new CustomEvent('avenize:consent-updated', { detail: { marketing: true } }))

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


describe('Consent withdrawal race', () => {
  it('discards queued events when marketing consent is withdrawn before the Pixel script loads', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const mod = await loadModule()

    mod.trackPageView()
    const script = document.head.querySelector<HTMLScriptElement>('script[src*="fbevents"]')
    expect(script).not.toBeNull()

    // Model the loaded vendor library taking over the bootstrap function.
    const loadedFbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = loadedFbq
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: false, functional: false }))
    script!.dispatchEvent(new Event('load'))

    expect(loadedFbq).not.toHaveBeenCalled()

    // A later re-grant may send new events, but must not replay the old PageView.
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    mod.trackViewContent('pricing')
    expect(loadedFbq).toHaveBeenCalledTimes(1)
    expect(loadedFbq).toHaveBeenCalledWith('track', 'ViewContent', { content_name: 'pricing' })
  })
})
