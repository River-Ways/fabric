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

  it('stops emitting events after marketing consent is withdrawn', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPageView()
    expect(fbq).toHaveBeenCalledWith('track', 'PageView', undefined)
    fbq.mockClear()

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    mod.trackViewContent('pricing')
    mod.trackPurchase(15000, 'NGN', 'avz_ref_withdrawn')

    expect(fbq).not.toHaveBeenCalled()
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_withdrawn')).toBeNull()
  })

  it('discards queued events before sending revoke when consent is withdrawn during script load', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const mod = await loadModule()

    // No vendor fbq exists yet, so the application bootstrap queues init and PageView.
    mod.trackPageView()
    const script = document.head.querySelector('script[src*="fbevents"]') as HTMLScriptElement
    expect(script).not.toBeNull()

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    mod.setMetaPixelConsent(false)

    // Simulate the vendor script finishing after withdrawal. Only revoke may flush.
    const vendorFbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = vendorFbq
    script.onload?.(new Event('load'))

    expect(vendorFbq).toHaveBeenCalledTimes(1)
    expect(vendorFbq).toHaveBeenCalledWith('consent', 'revoke')
    expect(vendorFbq).not.toHaveBeenCalledWith('track', 'PageView', undefined)
  })

  it('sends Meta an explicit revoke signal when marketing consent is withdrawn', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPageView()
    fbq.mockClear()
    mod.setMetaPixelConsent(false)

    expect(fbq).toHaveBeenCalledTimes(1)
    expect(fbq).toHaveBeenCalledWith('consent', 'revoke')
  })

  it('sends Meta an explicit grant signal only after marketing consent is stored', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.setMetaPixelConsent(true)

    expect(fbq).toHaveBeenCalledWith('init', 'px_123')
    expect(fbq).toHaveBeenCalledWith('consent', 'grant')
  })

  it('does not load Meta Pixel merely to communicate a denied preference', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    const mod = await loadModule()

    mod.setMetaPixelConsent(false)

    expect(window.fbq).toBeUndefined()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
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
  it('does not consume the dedupe key before consent, then records the first permitted Purchase', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false }))
    const fbq = vi.fn()
    // @ts-expect-error test stub
    window.fbq = fbq
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')
    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_consent')).toBeNull()
    expect(fbq.mock.calls.filter((c) => c[1] === 'Purchase')).toHaveLength(0)

    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    mod.trackPurchase(15000, 'NGN', 'avz_ref_consent')

    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_consent')).toBe('1')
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

  it('does not consume a verified purchase key when no Pixel is configured', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    const mod = await loadModule()

    mod.trackPurchase(15000, 'NGN', 'avz_ref_no_pixel')

    expect(window.sessionStorage.getItem('avz_px_purchase_avz_ref_no_pixel')).toBeNull()
    expect(window.fbq).toBeUndefined()
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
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
