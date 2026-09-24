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
})
