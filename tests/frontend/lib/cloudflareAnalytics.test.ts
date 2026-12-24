import { afterEach, describe, expect, it, vi } from 'vitest'

async function loadModule() {
  vi.resetModules()
  return await import('../../../src/lib/cloudflareAnalytics')
}

afterEach(() => {
  vi.unstubAllEnvs()
  document.head.querySelectorAll('script[data-avenize-cloudflare-analytics]').forEach((script) => script.remove())
})

describe('Cloudflare Web Analytics consent gate', () => {
  it('does not inject a beacon before analytics consent', async () => {
    vi.stubEnv('VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN', 'a'.repeat(32))
    const mod = await loadModule()
    mod.syncCloudflareAnalyticsConsent(false)
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()
  })

  it('fails closed when the public site token is absent or malformed', async () => {
    vi.stubEnv('VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN', '')
    const mod = await loadModule()
    mod.syncCloudflareAnalyticsConsent(true)
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()
    vi.stubEnv('VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN', 'not-a-token')
    const second = await loadModule()
    second.syncCloudflareAnalyticsConsent(true)
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()
  })

  it('loads one beacon only after explicit analytics consent', async () => {
    const token = 'a'.repeat(32)
    vi.stubEnv('VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN', token)
    const mod = await loadModule()
    mod.syncCloudflareAnalyticsConsent(true)
    mod.syncCloudflareAnalyticsConsent(true)
    const scripts = document.querySelectorAll<HTMLScriptElement>('script[data-avenize-cloudflare-analytics]')
    expect(scripts).toHaveLength(1)
    expect(scripts[0].src).toBe('https://static.cloudflareinsights.com/beacon.min.js')
    expect(JSON.parse(scripts[0].dataset.cfBeacon || '{}')).toEqual({ token, spa: true })
  })

  it('removes the beacon element when analytics consent is withdrawn', async () => {
    vi.stubEnv('VITE_CLOUDFLARE_WEB_ANALYTICS_TOKEN', 'a'.repeat(32))
    const mod = await loadModule()
    mod.syncCloudflareAnalyticsConsent(true)
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).not.toBeNull()
    mod.syncCloudflareAnalyticsConsent(false)
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()
  })
})
