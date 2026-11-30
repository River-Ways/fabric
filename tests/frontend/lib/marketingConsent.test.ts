// @vitest-environment jsdom
import { beforeEach, describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const source = readFileSync(new URL('../../../public/marketing-consent.js', import.meta.url), 'utf8')

function bootMarketingConsent() {
  new Function('window', 'document', source)(window, document)
  document.dispatchEvent(new Event('DOMContentLoaded'))
}

describe('static marketing consent bootstrap', () => {
  beforeEach(() => {
    document.head.innerHTML = ''
    document.body.innerHTML = ''
    localStorage.clear()
    window.dataLayer = []
    delete window.gtag
    delete window.__avenizeMarketingConsentLoaded
  })

  it('does not request GTM before a visitor grants optional consent', () => {
    bootMarketingConsent()

    expect(document.querySelector('script[src*="googletagmanager.com/gtm.js"]')).toBeNull()
    expect(document.querySelector('.av-cookie-panel')).not.toBeNull()
  })

  it('loads only the marketing container after marketing consent is granted', () => {
    bootMarketingConsent()
    const marketing = document.querySelector<HTMLInputElement>('#av-cookie-marketing')
    expect(marketing).not.toBeNull()
    marketing!.checked = true
    document.querySelector<HTMLButtonElement>('.av-cookie-button.av-cookie-secondary:last-child')?.click()

    const script = document.querySelector<HTMLScriptElement>('script[data-avenize-marketing-gtm]')
    expect(script?.src).toContain('GTM-KJT3DL6K')
    expect(localStorage.getItem('cookie_consent')).toContain('"marketing":true')
    expect(window.dataLayer.some((entry: any) => entry?.event === 'avenizeConsentUpdate')).toBe(true)
  })

  it('keeps GTM unloaded when optional consent is rejected', () => {
    bootMarketingConsent()
    document.querySelector<HTMLButtonElement>('.av-cookie-button.av-cookie-secondary')?.click()
    expect(document.querySelector('script[data-avenize-marketing-gtm]')).toBeNull()
  })
})
