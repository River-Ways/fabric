import { describe, it, expect, vi, afterEach } from 'vitest'

async function loadModule() {
  vi.resetModules()
  return await import('../../../src/lib/metaPixel')
}

function dataLayer(): Array<Record<string, unknown>> {
  return (window as Window & { dataLayer?: Array<Record<string, unknown>> }).dataLayer ?? []
}

function cleanup() {
  vi.unstubAllEnvs()
  delete (window as Window & { dataLayer?: unknown[] }).dataLayer
  window.localStorage.clear()
  window.sessionStorage.clear()
  document.head.querySelectorAll('script[src*="fbevents"]').forEach((script) => script.remove())
}

afterEach(cleanup)

describe('Meta GTM event bridge', () => {
  it('is a complete no-op without VITE_META_PIXEL_ID', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', '')
    const mod = await loadModule()
    expect(mod.isMetaPixelEnabled()).toBe(false)
    mod.setMarketingConsent(true)
    mod.trackPageView()
    mod.trackViewContent('pricing')
    expect(dataLayer()).toEqual([])
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('does not publish marketing events before affirmative marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()
    mod.trackPageView()
    mod.trackViewContent('pricing')
    expect(dataLayer()).toEqual([])
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('publishes a consent grant and one public PageView to GTM', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: false, marketing: true, functional: false }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    mod.trackPageView()

    expect(dataLayer()).toEqual([
      { event: 'avenizeMetaConsentUpdate', avenizeMarketingConsent: true, metaPixelId: 'px_123' },
      {
        event: 'avenizeMetaEvent',
        avenizeMarketingConsent: true,
        metaPixelId: 'px_123',
        metaEventName: 'PageView',
        metaEventParams: {},
      },
    ])
    expect(document.head.querySelector('script[src*="fbevents"]')).toBeNull()
  })

  it('publishes ViewContent parameters only with marketing consent', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, analytics: true, marketing: true, functional: false }))
    const mod = await loadModule()

    mod.trackViewContent('pricing')

    expect(dataLayer()).toEqual([
      {
        event: 'avenizeMetaEvent',
        avenizeMarketingConsent: true,
        metaPixelId: 'px_123',
        metaEventName: 'ViewContent',
        metaEventParams: { content_name: 'pricing' },
      },
    ])
  })

  it('publishes withdrawal and suppresses later marketing events', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    const mod = await loadModule()

    mod.setMarketingConsent(false)
    mod.trackViewContent('pricing')

    expect(dataLayer()).toEqual([
      { event: 'avenizeMetaConsentUpdate', avenizeMarketingConsent: false, metaPixelId: 'px_123' },
    ])
  })

  it('never publishes automatic PageView events from authenticated workspace routes', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/app/finance')
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    mod.trackPageView()

    expect(dataLayer().filter((event) => event.metaEventName === 'PageView')).toHaveLength(0)
  })

  it('deduplicates the current page while allowing a new public route', async () => {
    vi.stubEnv('VITE_META_PIXEL_ID', 'px_123')
    window.localStorage.setItem('cookie_consent', JSON.stringify({ essential: true, marketing: true }))
    window.history.replaceState({}, '', '/pricing')
    const mod = await loadModule()

    mod.setMarketingConsent(true)
    mod.trackPageView()
    expect(dataLayer().filter((event) => event.metaEventName === 'PageView')).toHaveLength(1)

    window.history.pushState({}, '', '/signup')
    mod.trackPageView()
    expect(dataLayer().filter((event) => event.metaEventName === 'PageView')).toHaveLength(2)
  })
})
