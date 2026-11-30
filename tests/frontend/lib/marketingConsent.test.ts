// @vitest-environment jsdom
import { beforeEach, describe, expect, it } from 'vitest'
import { readFileSync } from 'node:fs'

const source = readFileSync(new URL('../../../public/marketing-consent.js', import.meta.url), 'utf8')

const testWindow = window as Window & { dataLayer?: any[]; gtag?: (...args: any[]) => void; __avenizeMarketingConsentLoaded?: boolean }

function bootMarketingConsent() {
  new Function('window', 'document', source)(window, document)
  document.dispatchEvent(new Event('DOMContentLoaded'))
}

describe('static marketing consent bootstrap', () => {
  beforeEach(() => {
    document.head.innerHTML = ''
    document.body.innerHTML = ''
    localStorage.clear()
    testWindow.dataLayer = []
    delete testWindow.gtag
    delete testWindow.__avenizeMarketingConsentLoaded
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
    document.querySelectorAll<HTMLButtonElement>('.av-cookie-actions button')[1]?.click()

    const script = document.querySelector<HTMLScriptElement>('script[data-avenize-marketing-gtm]')
    expect(script?.src).toContain('GTM-KJT3DL6K')
    expect(localStorage.getItem('cookie_consent')).toContain('"marketing":true')
    expect((testWindow.dataLayer || []).some((entry: any) => entry?.event === 'avenizeConsentUpdate')).toBe(true)
  })

  it('keeps GTM unloaded when optional consent is rejected', () => {
    bootMarketingConsent()
    document.querySelector<HTMLButtonElement>('.av-cookie-button.av-cookie-secondary')?.click()
    expect(document.querySelector('script[data-avenize-marketing-gtm]')).toBeNull()
  })
})
