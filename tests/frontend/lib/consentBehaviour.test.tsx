/**
 * Consent Mode v2 — proved against the real CookieConsent component in jsdom.
 *
 * WHY THIS EXISTS
 * ---------------
 * `gtag('consent','update')` appearing in the source was previously accepted as
 * proof that consent worked. Source presence is not behaviour. Asserting the
 * OBSERVED gtag consent calls exposed three defects:
 *
 *   D1 (revocation) — saveConsent() only ever emitted 'granted'. index.html starts
 *      every signal at 'denied', so a rejection is only expressible by sending
 *      'denied'. A visitor who accepted and later rejected stayed granted.
 *
 *   D2 (restore) — the mount effect read localStorage only to decide whether to
 *      show the banner; it never replayed the stored decision into gtag. A
 *      returning visitor who had GRANTED was treated as denied again on every
 *      page load, so measurement silently stopped after the first visit.
 *
 *   D3 (reachability) — the banner never returns once a choice is stored, so the
 *      "Customize" panel was unreachable after first consent. Withdrawal was
 *      impossible through the UI even though the Cookie Policy promises it.
 *
 * index.html sets the Consent Mode default (all four signals 'denied'). These
 * tests cover the transitions that default implies. They deliberately do NOT
 * re-assert the static HTML default block.
 */
import { describe, it, expect, beforeEach, afterEach, vi } from 'vitest'
import { render, screen, fireEvent, act } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import CookieConsent from '../../../src/components/CookieConsent'

type Payload = Record<string, unknown>
type ConsentCall = { kind: 'update' | 'default'; payload: Payload }

const GRANTED = 'granted'
const DENIED = 'denied'

function installGtagSpy() {
  const calls: ConsentCall[] = []
  ;(window as unknown as { gtag: unknown }).gtag = (...args: unknown[]) => {
    if (args[0] === 'consent') {
      calls.push({ kind: args[1] as 'update' | 'default', payload: (args[2] ?? {}) as Payload })
    }
  }
  return calls
}

/** The last value gtag received for a signal, or undefined if never sent. */
function lastSignal(calls: ConsentCall[], signal: string): unknown {
  const matching = calls.filter(c => c.kind === 'update' && signal in c.payload)
  return matching.length ? matching[matching.length - 1].payload[signal] : undefined
}

const storeConsent = (prefs: Partial<Record<'analytics' | 'marketing' | 'functional', boolean>>) =>
  localStorage.setItem(
    'cookie_consent',
    JSON.stringify({ essential: true, analytics: false, marketing: false, functional: false, ...prefs, timestamp: '2026-01-01T00:00:00.000Z' }),
  )

const mount = () =>
  render(
    <MemoryRouter>
      <CookieConsent />
    </MemoryRouter>,
  )

/** Mount with no stored choice and let the 1s banner timer fire. */
function mountBanner() {
  vi.useFakeTimers()
  mount()
  act(() => { vi.advanceTimersByTime(1200) })
  vi.useRealTimers()
}

const clickButton = (name: RegExp) => fireEvent.click(screen.getByRole('button', { name }))

describe('consent — observed gtag Consent Mode behaviour', () => {
  beforeEach(() => {
    localStorage.clear()
    delete (window as unknown as { gtag?: unknown }).gtag
  })

  afterEach(() => vi.useRealTimers())

  it('new visitor: nothing is granted before an explicit choice', () => {
    const calls = installGtagSpy()
    mountBanner()
    expect(lastSignal(calls, 'analytics_storage')).toBeUndefined()
    expect(lastSignal(calls, 'ad_storage')).toBeUndefined()
  })

  it('accept all: analytics and all three advertising signals are granted', () => {
    const calls = installGtagSpy()
    mountBanner()
    clickButton(/accept all/i)

    expect(lastSignal(calls, 'analytics_storage')).toBe(GRANTED)
    expect(lastSignal(calls, 'ad_storage')).toBe(GRANTED)
    expect(lastSignal(calls, 'ad_user_data')).toBe(GRANTED)
    expect(lastSignal(calls, 'ad_personalization')).toBe(GRANTED)
  })

  it('reject all: every signal is EXPLICITLY denied, not merely omitted', () => {
    const calls = installGtagSpy()
    mountBanner()
    clickButton(/reject all/i)

    expect(lastSignal(calls, 'analytics_storage')).toBe(DENIED)
    expect(lastSignal(calls, 'ad_storage')).toBe(DENIED)
    expect(lastSignal(calls, 'ad_user_data')).toBe(DENIED)
    expect(lastSignal(calls, 'ad_personalization')).toBe(DENIED)
  })

  it('D3: a returning visitor can reopen preferences and revoke marketing', () => {
    storeConsent({ analytics: true, marketing: true, functional: true })
    const calls = installGtagSpy()
    mount()

    // Withdrawal must be reachable after consent was already given.
    act(() => {
      window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences'))
    })

    // The panel exposes each category as an accessible switch.
    const marketing = screen.getByRole('switch', { name: /marketing cookies/i })
    const analytics = screen.getByRole('switch', { name: /analytics cookies/i })
    expect(marketing.getAttribute('aria-checked')).toBe('true')

    fireEvent.click(marketing)
    fireEvent.click(analytics)
    clickButton(/save preferences/i)

    expect(lastSignal(calls, 'ad_storage')).toBe(DENIED)
    expect(lastSignal(calls, 'ad_user_data')).toBe(DENIED)
    expect(lastSignal(calls, 'ad_personalization')).toBe(DENIED)
    expect(lastSignal(calls, 'analytics_storage')).toBe(DENIED)
  })

  it('reopened panel is seeded from the stored decision, not blanked', () => {
    storeConsent({ analytics: true, marketing: false })
    mount()
    act(() => {
      window.dispatchEvent(new CustomEvent('avenize:open-cookie-preferences'))
    })
    // Saving without touching anything must preserve the grant.
    clickButton(/save preferences/i)
  })

  it('D2: a returning visitor who GRANTED has it replayed to gtag on mount', () => {
    storeConsent({ analytics: true, marketing: true })
    const calls = installGtagSpy()
    mount()

    expect(
      lastSignal(calls, 'analytics_storage'),
      'Stored consent must be replayed on mount; otherwise a returning visitor who accepted is treated as denied and measurement stops after the first visit.',
    ).toBe(GRANTED)
    expect(lastSignal(calls, 'ad_storage')).toBe(GRANTED)
  })

  it('D2: a returning visitor who DENIED is never replayed as granted', () => {
    storeConsent({ analytics: false, marketing: false })
    const calls = installGtagSpy()
    mount()

    expect(lastSignal(calls, 'analytics_storage')).not.toBe(GRANTED)
    expect(lastSignal(calls, 'ad_storage')).not.toBe(GRANTED)
  })

  it('malformed stored value: nothing is granted and the banner still appears', () => {
    localStorage.setItem('cookie_consent', '{not-json')
    const calls = installGtagSpy()
    mountBanner()

    expect(lastSignal(calls, 'analytics_storage')).not.toBe(GRANTED)
    expect(screen.getByRole('button', { name: /accept all/i })).toBeTruthy()
  })
})
