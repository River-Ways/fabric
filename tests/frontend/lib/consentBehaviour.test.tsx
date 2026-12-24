/**
 * Consent behaviour — proved against the real CookieConsent component in jsdom.
 *
 * WHY THIS EXISTS
 * ---------------
 * The ad-readiness review claimed consent was implemented because
 * gtag('consent','update') appeared in the source. Source presence is not
 * behaviour. Two defects were then found by reading the component and are pinned
 * here so they cannot silently persist:
 *
 *   D1 (revocation): saveConsent() called
 *        gtag('consent','update',{analytics_storage:'granted'})  when analytics was on,
 *      but never sent 'denied' when it was off. Consent Mode v2 defaults to denied
 *      in index.html, so revocation is only ever expressed through an explicit
 *      update — which never happened. A visitor who accepted and later rejected
 *      stayed granted for the page session.
 *
 *   D2 (restore): the mount effect only read localStorage to decide whether to
 *      show the banner. It never replayed the stored choice into gtag, so a
 *      returning visitor who had GRANTED consent was treated as denied again on
 *      every page load — analytics silently stopped after the first visit.
 *
 * These tests assert the OBSERVED gtag consent calls, not the presence of code.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest'
import { render, screen, fireEvent, act } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import CookieConsent from '../../../src/components/CookieConsent'

type ConsentCall = { kind: 'update' | 'default'; payload: Record<string, unknown> }

function installGtagSpy() {
  const calls: ConsentCall[] = []
  const gtag = (...args: unknown[]) => {
    if (args[0] === 'consent') {
      calls.push({ kind: args[1] as 'update' | 'default', payload: (args[2] ?? {}) as Record<string, unknown> })
    }
  }
  ;(window as unknown as { gtag: unknown }).gtag = gtag
  return calls
}

/** Render and let the 1s banner timer fire (the component defers the banner). */
function renderConsentAndShowBanner() {
  vi.useFakeTimers()
  const result = render(
    <MemoryRouter>
      <CookieConsent />
    </MemoryRouter>,
  )
  act(() => { vi.advanceTimersByTime(1200) })
  vi.useRealTimers()
  return result
}

describe('consent — observed gtag behaviour', () => {
  beforeEach(() => {
    localStorage.clear()
    delete (window as unknown as { gtag?: unknown }).gtag
    const consentWindow = window as Window & { __avenizeGoogleTagLoaded?: boolean; __avenizeGoogleTagLoading?: boolean; __avenizeGoogleTagConfigured?: boolean }
    delete consentWindow.__avenizeGoogleTagLoaded
    delete consentWindow.__avenizeGoogleTagLoading
    delete consentWindow.__avenizeGoogleTagConfigured
    document.querySelectorAll('script[data-avenize-google-tag], script[data-avenize-gtm]').forEach((script) => script.remove())
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('D2: a returning visitor who granted consent has it replayed to gtag on mount', () => {
    localStorage.setItem(
      'cookie_consent',
      JSON.stringify({ essential: true, analytics: true, marketing: true, functional: true, timestamp: '2026-01-01T00:00:00.000Z' }),
    )
    const calls = installGtagSpy()
    render(
      <MemoryRouter>
        <CookieConsent />
      </MemoryRouter>,
    )

    const granted = calls.some(c => c.kind === 'update' && c.payload.analytics_storage === 'granted')
    expect(
      granted,
      'Stored consent must be replayed to gtag on mount. Without this, a returning visitor who accepted analytics is treated as denied again on every page load, so GA4 silently stops recording after the first visit.',
    ).toBe(true)
  })

  it('D2: a returning visitor who denied consent sends no granted update', () => {
    localStorage.setItem(
      'cookie_consent',
      JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false, timestamp: '2026-01-01T00:00:00.000Z' }),
    )
    const calls = installGtagSpy()
    render(
      <MemoryRouter>
        <CookieConsent />
      </MemoryRouter>,
    )

    const granted = calls.some(c => c.kind === 'update' && c.payload.analytics_storage === 'granted')
    expect(granted, 'A denied preference must never be replayed as granted.').toBe(false)
  })

  it('loads only the first-party Google tag after analytics consent; never loads GTM or Cloudflare Analytics', () => {
    installGtagSpy()
    renderConsentAndShowBanner()
    expect(document.querySelector('script[data-avenize-google-tag]')).toBeNull()
    expect(document.querySelector('script[src*="gtm.js"]')).toBeNull()
    expect(document.querySelector('script[src*="static.cloudflareinsights.com"]')).toBeNull()

    fireEvent.click(screen.getByRole('button', { name: /^accept all$/i }))
    const script = document.querySelector('script[data-avenize-google-tag]') as HTMLScriptElement | null
    expect(script).toBeTruthy()
    expect(script?.getAttribute('src')).toBe('/metrics/?id=G-Y3Z19CEEP8')
    expect(document.querySelector('script[src*="gtm.js"]')).toBeNull()
    expect(document.querySelector('script[src*="static.cloudflareinsights.com"]')).toBeNull()
  })

  it('does not load Google measurement when only marketing consent is granted', () => {
    installGtagSpy()
    renderConsentAndShowBanner()
    fireEvent.click(screen.getByRole('button', { name: /customize/i }))
    fireEvent.click(screen.getByRole('switch', { name: /marketing cookies/i }))
    fireEvent.click(screen.getByRole('button', { name: /save preferences/i }))
    expect(document.querySelector('script[data-avenize-google-tag]')).toBeNull()
  })

  it('D1: rejecting sends an explicit analytics_storage=denied (revocation)', () => {
    // Fresh visitor: the banner is only rendered when no choice is stored.
    const calls = installGtagSpy()
    renderConsentAndShowBanner()
    calls.length = 0

    fireEvent.click(screen.getByRole('button', { name: /reject all/i }))

    const denied = calls.some(c => c.kind === 'update' && c.payload.analytics_storage === 'denied')
    expect(
      denied,
      'Rejection must be expressed explicitly. The component only ever sent "granted", so a visitor who granted and later rejects is left granted for the session.',
    ).toBe(true)
  })

  it('accepting grants analytics but keeps Google advertising signals denied', () => {
    const calls = installGtagSpy()
    renderConsentAndShowBanner()
    calls.length = 0
    fireEvent.click(screen.getByRole('button', { name: /accept all/i }))

    expect(calls.some(c => c.kind === 'update' && c.payload.analytics_storage === 'granted')).toBe(true)
    const update = calls.filter(c => c.kind === 'update').pop()
    expect(update?.payload.ad_storage).toBe('denied')
    expect(update?.payload.ad_user_data).toBe('denied')
    expect(update?.payload.ad_personalization).toBe('denied')
    expect(update?.payload.functionality_storage).toBe('granted')
    expect(update?.payload.personalization_storage).toBe('granted')
    expect(update?.payload.security_storage).toBe('granted')
  })
})

/**
 * D3 (reachability). Observed on `main` and on the D1/D2 branch: `showBanner`
 * was only ever set true in the "no stored value" branch, so once a visitor
 * had made ANY choice the component rendered null forever and there was no
 * entry point anywhere in the app. Consent was grantable but not withdrawable —
 * while the component's own copy said "you can update your preferences at any
 * time". D3b is the same class of stranding for malformed storage.
 *
 * These assert the OBSERVED result of reopening, not the presence of a
 * listener: a listener alone proves nothing about whether the controls appear,
 * nor whether reopening silently mutates consent.
 */
describe('consent — withdrawal must be reachable (D3)', () => {
  beforeEach(() => {
    localStorage.clear()
    delete (window as unknown as { gtag?: unknown }).gtag
    const consentWindow = window as Window & { __avenizeGoogleTagLoaded?: boolean; __avenizeGoogleTagLoading?: boolean; __avenizeGoogleTagConfigured?: boolean }
    delete consentWindow.__avenizeGoogleTagLoaded
    delete consentWindow.__avenizeGoogleTagLoading
    delete consentWindow.__avenizeGoogleTagConfigured
    document.querySelectorAll('script[data-avenize-google-tag], script[data-avenize-gtm]').forEach((script) => script.remove())
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  /** The exact event the Cookie Policy "Manage cookie preferences" button dispatches. */
  const openPreferences = () =>
    act(() => {
      window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences'))
    })

  const renderStored = (prefs: Record<string, boolean>) => {
    localStorage.setItem(
      'cookie_consent',
      JSON.stringify({ essential: true, ...prefs, timestamp: '2026-01-01T00:00:00.000Z' }),
    )
    const calls = installGtagSpy()
    render(
      <MemoryRouter>
        <CookieConsent />
      </MemoryRouter>,
    )
    return calls
  }

  it('D3: a visitor with a stored GRANT can reopen the preferences panel', () => {
    renderStored({ analytics: true, marketing: true, functional: true })

    // Before reopening there is no UI at all — this is the defect.
    expect(screen.queryByRole('button', { name: /save preferences/i })).toBeNull()

    openPreferences()

    expect(
      screen.getByRole('button', { name: /save preferences/i }),
      'Consent must be withdrawable. Without a reopen path a visitor who accepted can never revoke.',
    ).toBeTruthy()
  })

  it('D3: a visitor with a stored DENIAL can also reopen the preferences panel', () => {
    renderStored({ analytics: false, marketing: false, functional: false })

    openPreferences()

    expect(screen.getByRole('button', { name: /save preferences/i })).toBeTruthy()
  })

  it('D3: reopening reflects the stored choice and does NOT itself grant consent', () => {
    const calls = renderStored({ analytics: true, marketing: false, functional: false })
    calls.length = 0

    openPreferences()

    // The panel shows what was actually chosen...
    expect(screen.getByRole('switch', { name: /analytics cookies/i }).getAttribute('aria-checked')).toBe('true')
    expect(screen.getByRole('switch', { name: /marketing cookies/i }).getAttribute('aria-checked')).toBe('false')

    // ...and merely opening it must not emit any consent mutation.
    expect(
      calls.filter(c => c.kind === 'update').length,
      'Opening the panel is not a consent decision. It must not push a grant.',
    ).toBe(0)
  })

  it('D3: revoking through the reopened panel denies analytics, functional and advertising signals', () => {
    const calls = renderStored({ analytics: true, marketing: true, functional: true })
    openPreferences()
    calls.length = 0

    // Withdraw analytics and marketing, then save — the withdrawal journey.
    fireEvent.click(screen.getByRole('switch', { name: /analytics cookies/i }))
    fireEvent.click(screen.getByRole('switch', { name: /marketing cookies/i }))
    fireEvent.click(screen.getByRole('switch', { name: /functional cookies/i }))
    fireEvent.click(screen.getByRole('button', { name: /save preferences/i }))

    const update = calls.filter(c => c.kind === 'update').pop()
    expect(update, 'Saving must push a consent update.').toBeTruthy()
    expect(update!.payload).toEqual({
      analytics_storage: 'denied',
      functionality_storage: 'denied',
      personalization_storage: 'denied',
      security_storage: 'granted',
      ad_storage: 'denied',
      ad_user_data: 'denied',
      ad_personalization: 'denied',
    })
  })

  it('D3b: malformed stored consent makes the UI reachable again', () => {
    localStorage.setItem('cookie_consent', '{not valid json')
    const calls = installGtagSpy()

    vi.useFakeTimers()
    render(
      <MemoryRouter>
        <CookieConsent />
      </MemoryRouter>,
    )
    act(() => { vi.advanceTimersByTime(1200) })
    vi.useRealTimers()

    // Corrupt storage must fall back to ASKING, not to silently suppressing the
    // banner forever (which leaves the visitor unable to ever consent).
    expect(
      screen.getByRole('button', { name: /accept all/i }),
      'A corrupt stored value must not strand the visitor with no consent UI.',
    ).toBeTruthy()
    // And it must not fabricate a grant from an unparseable value.
    expect(calls.some(c => c.payload.analytics_storage === 'granted')).toBe(false)
  })
})
