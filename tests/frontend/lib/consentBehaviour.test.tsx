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
    // CookieConsent injects third-party scripts as document-level side effects.
    // Testing Library unmounts React trees but does not remove those scripts, so
    // clear the consent-scoped tags to keep each observed-behaviour test isolated.
    document.querySelectorAll('script[data-avenize-cloudflare-analytics], script[data-avenize-gtm]').forEach((script) => script.remove())
    const w = window as Window & { gtag?: unknown; __avenizeGtmLoaded?: boolean; __avenizeGa4Configured?: boolean }
    delete w.gtag
    delete w.__avenizeGtmLoaded
    delete w.__avenizeGa4Configured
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

  it('accepting sends granted for analytics and marketing', () => {
    const calls = installGtagSpy()
    renderConsentAndShowBanner()
    calls.length = 0
    fireEvent.click(screen.getByRole('button', { name: /accept all/i }))

    expect(calls.some(c => c.kind === 'update' && c.payload.analytics_storage === 'granted')).toBe(true)
    expect(calls.some(c => c.kind === 'update' && c.payload.ad_storage === 'granted')).toBe(true)
  })

  it('loads the manual Cloudflare Web Analytics beacon only after analytics consent', () => {
    renderConsentAndShowBanner()
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()

    fireEvent.click(screen.getByRole('button', { name: /accept all/i }))

    const beacon = document.querySelector<HTMLScriptElement>('script[data-avenize-cloudflare-analytics]')
    expect(beacon).not.toBeNull()
    expect(beacon?.src).toBe('https://static.cloudflareinsights.com/beacon.min.js')
    expect(beacon?.dataset.cfBeacon).toContain('318252bafa3c41a0ac50cf50b95cee40')
  })
  it('loads GTM when marketing consent is granted without analytics consent', () => {
    renderConsentAndShowBanner()
    fireEvent.click(screen.getByRole('button', { name: /customize/i }))
    fireEvent.click(screen.getByRole('switch', { name: /marketing cookies/i }))
    fireEvent.click(screen.getByRole('button', { name: /save preferences/i }))

    const gtm = document.querySelector<HTMLScriptElement>('script[data-avenize-gtm]')
    expect(gtm, 'Marketing-only consent must load GTM so consent-gated advertising tags can run.').not.toBeNull()
    expect(gtm?.src).toContain('id=GTM-P5V9QWQX')
    expect(document.querySelector('script[data-avenize-cloudflare-analytics]')).toBeNull()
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

  it('D3: revoking through the reopened panel denies all four consent signals', () => {
    const calls = renderStored({ analytics: true, marketing: true, functional: true })
    openPreferences()
    calls.length = 0

    // Withdraw analytics and marketing, then save — the withdrawal journey.
    fireEvent.click(screen.getByRole('switch', { name: /analytics cookies/i }))
    fireEvent.click(screen.getByRole('switch', { name: /marketing cookies/i }))
    fireEvent.click(screen.getByRole('button', { name: /save preferences/i }))

    const update = calls.filter(c => c.kind === 'update').pop()
    expect(update, 'Saving must push a consent update.').toBeTruthy()
    expect(update!.payload).toEqual({
      analytics_storage: 'denied',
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
