import { describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = resolve(import.meta.dirname, '../../..')

describe('Cloudflare analytics consent contract', () => {
  const consent = readFileSync(resolve(root, 'src/components/CookieConsent.tsx'), 'utf8')
  const shell = readFileSync(resolve(root, 'index.html'), 'utf8')

  it('has current Cloudflare account evidence that automatic injection is disabled', () => {
    const evidence = JSON.parse(readFileSync(resolve(root, 'governance/external-evidence/cloudflare-web-analytics.json'), 'utf8'))
    expect(evidence.hostname).toBe('avenize.com')
    expect(evidence.auto_install).toBe(false)
    expect(evidence.zone_rum_status).toBe('on')
    expect(evidence.site_enabled).toBe(true)
    expect(evidence.verified_on).toBe('2026-12-01')
  })

  it('does not bootstrap the Cloudflare beacon from the HTML shell', () => {
    expect(shell).not.toContain('static.cloudflareinsights.com/beacon.min.js')
  })

  it('loads the beacon only through the analytics-consent guard', () => {
    expect(consent).toContain("if (!prefs.analytics || typeof document === 'undefined') return")
    expect(consent).toContain("script.dataset.avenizeCloudflareAnalytics = 'true'")
    expect(consent).toContain('ensureCloudflareAnalyticsLoaded(restored)')
    expect(consent).toContain('ensureCloudflareAnalyticsLoaded(prefs)')
  })

  it('persists withdrawal before unloading third-party runtimes', () => {
    const previousConsent = consent.indexOf('previous: Partial<CookiePreferences>')
    const persist = consent.indexOf("localStorage.setItem('cookie_consent'")
    const reload = consent.indexOf('window.location.reload()')
    expect(previousConsent).toBeGreaterThan(-1)
    expect(persist).toBeGreaterThan(previousConsent)
    expect(reload).toBeGreaterThan(persist)
    expect(consent).toContain('previous.analytics === true && !prefs.analytics')
    expect(consent).toContain('previous.marketing === true && !prefs.marketing')
  })
})
