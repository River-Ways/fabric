import { beforeEach, describe, expect, it } from 'vitest'
import { render } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import CookieConsent from '../../../src/components/CookieConsent'

describe('GA4 initialization consent boundary', () => {
  const calls: unknown[][] = []

  beforeEach(() => {
    calls.length = 0
    localStorage.clear()
    document.querySelectorAll('script[data-avenize-gtm], script[data-avenize-cloudflare-analytics]').forEach((script) => script.remove())
    const w = window as Window & {
      gtag?: (...args: unknown[]) => void
      __avenizeGa4Configured?: boolean
      __avenizeGtmLoaded?: boolean
    }
    delete w.__avenizeGa4Configured
    delete w.__avenizeGtmLoaded
    w.gtag = (...args: unknown[]) => calls.push(args)
  })

  it('does not configure GA4 before a visitor makes an analytics choice', () => {
    render(<MemoryRouter><CookieConsent /></MemoryRouter>)

    expect(calls.some(([command]) => command === 'config')).toBe(false)
  })

  it('configures GA4 for a returning visitor who granted analytics consent', () => {
    localStorage.setItem('cookie_consent', JSON.stringify({
      essential: true,
      analytics: true,
      marketing: false,
      functional: false,
    }))

    render(<MemoryRouter><CookieConsent /></MemoryRouter>)

    expect(calls).toContainEqual(['config', 'G-Y3Z19CEEP8'])
    expect(calls).toContainEqual(['consent', 'update', {
      analytics_storage: 'granted',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
    }])
  })

  it('does not configure GA4 for marketing-only consent', () => {
    localStorage.setItem('cookie_consent', JSON.stringify({
      essential: true,
      analytics: false,
      marketing: true,
      functional: false,
    }))

    render(<MemoryRouter><CookieConsent /></MemoryRouter>)

    expect(calls.some(([command]) => command === 'config')).toBe(false)
    expect(calls).toContainEqual(['consent', 'update', {
      analytics_storage: 'denied',
      ad_storage: 'granted',
      ad_user_data: 'granted',
      ad_personalization: 'granted',
    }])
  })
})
