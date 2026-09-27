/**
 * Attribution store behaviour — the first hop of the discovery → revenue loop.
 *
 * The parse function is unit-tested in discoveryIntel.test.ts. This suite pins
 * the STORE contract that the funnel depends on:
 *   - the last touch is what downstream (checkout/payments) reads,
 *   - the first touch is preserved once captured (first-touch attribution),
 *   - ad campaign fields (term/content/click ids) survive the round trip,
 *   - a legacy value written before those fields existed is read back safely.
 */
import { describe, it, expect, beforeEach, afterEach } from 'vitest'
import {
  captureAttribution,
  getStoredAttribution,
  clearStoredAttribution,
} from '../../../src/lib/attribution'

function setUrl(url: string, referrer = '') {
  // jsdom: replace the whole location for the module's window.location reads.
  window.history.replaceState({}, '', url)
  Object.defineProperty(document, 'referrer', { value: referrer, configurable: true })
}

describe('attribution store', () => {
  beforeEach(() => {
    localStorage.clear()
    setUrl('/')
  })

  afterEach(() => {
    clearStoredAttribution()
  })

  it('captures the first touch and the ad campaign fields it arrived with', () => {
    setUrl('/pricing?utm_source=google&utm_medium=cpc&utm_campaign=launch&utm_term=hr+software&utm_content=ad_b&gclid=g123')
    captureAttribution()

    const stored = getStoredAttribution()
    expect(stored).not.toBeNull()
    expect(stored!.lastTouch).toMatchObject({
      source: 'google',
      medium: 'cpc',
      campaign: 'launch',
      term: 'hr software',
      content: 'ad_b',
      gclid: 'g123',
    })
    // With no prior touch, first and last are the same visit.
    expect(stored!.firstTouch.gclid).toBe('g123')
    // Flat aliases mirror the latest touch for existing consumers.
    expect(stored!.campaign).toBe('launch')
    expect(stored!.gclid).toBe('g123')
  })

  it('preserves the original first touch when a later campaign touch arrives', () => {
    setUrl('/?utm_source=google&utm_medium=cpc&utm_campaign=launch')
    captureAttribution()
    setUrl('/pricing?utm_source=facebook&utm_medium=paid_social&utm_campaign=retarget&fbclid=f999')
    captureAttribution()

    const stored = getStoredAttribution()!
    expect(stored.firstTouch.source).toBe('google')
    expect(stored.firstTouch.campaign).toBe('launch')
    // Last touch reflects the most recent campaign, including its click id.
    expect(stored.lastTouch.source).toBe('facebook')
    expect(stored.lastTouch.fbclid).toBe('f999')
    expect(stored.source).toBe('facebook')
  })

  it('reads a legacy stored value (pre term/content/click-id) without crashing', () => {
    localStorage.setItem('avenize_attribution', JSON.stringify({
      source: 'google', medium: 'organic', campaign: 'old', landingPath: '/', referrer: 'https://google.com', capturedAt: '2026-01-01T00:00:00.000Z',
    }))
    const stored = getStoredAttribution()!
    expect(stored.lastTouch.source).toBe('google')
    expect(stored.lastTouch.term).toBeNull()
    expect(stored.lastTouch.gclid).toBeNull()
    // A legacy value is treated as both first and last touch.
    expect(stored.firstTouch.source).toBe('google')
  })

  it('does not store a touch when there is no provenance at all', () => {
    setUrl('/pricing')
    captureAttribution()
    expect(getStoredAttribution()).toBeNull()
  })

  it('captures click-id-only traffic (paid click with no UTM params)', () => {
    setUrl('/?gclid=g_only')
    captureAttribution()
    const stored = getStoredAttribution()!
    expect(stored.lastTouch.gclid).toBe('g_only')
  })

  it('preserves all supported ad click identifiers for downstream attribution', () => {
    setUrl('/?fbclid=fb_only&ttclid=tt_only&msclkid=ms_only')
    captureAttribution()
    const stored = getStoredAttribution()!
    expect(stored.lastTouch.fbclid).toBe('fb_only')
    expect(stored.lastTouch.ttclid).toBe('tt_only')
    expect(stored.lastTouch.msclkid).toBe('ms_only')
  })
})
