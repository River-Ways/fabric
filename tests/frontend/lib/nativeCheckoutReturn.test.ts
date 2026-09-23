import { describe, it, expect, beforeEach, vi, afterEach } from 'vitest'
import {
  NATIVE_CHECKOUT_SCHEME,
  clearPendingCheckout,
  isNativeHandoffReturn,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
  pendingCheckout,
  rememberPendingCheckout,
} from '../../../src/lib/nativeCheckoutReturn'

describe('nativeCheckoutReturn — payment round-trip hand-off', () => {
  beforeEach(() => {
    localStorage.clear()
    vi.useRealTimers()
  })
  afterEach(() => {
    vi.useRealTimers()
  })

  describe('nativeCheckoutReturnUrl', () => {
    it('builds a custom-scheme URL the native shell can intercept', () => {
      const url = nativeCheckoutReturnUrl('avz_ngn_abc123')
      expect(url).toBe(`${NATIVE_CHECKOUT_SCHEME}://checkout/return?reference=avz_ngn_abc123`)
    })

    it('percent-encodes a reference so it cannot break out of the query string', () => {
      const url = nativeCheckoutReturnUrl('a&b=c d')
      expect(url).toContain('reference=a%26b%3Dc%20d')
      expect(parseCheckoutReturn(url)).toBe('a&b=c d')
    })
  })

  describe('parseCheckoutReturn', () => {
    it('round-trips a reference built by nativeCheckoutReturnUrl', () => {
      expect(parseCheckoutReturn(nativeCheckoutReturnUrl('avz_ngn_xyz'))).toBe('avz_ngn_xyz')
    })

    it('returns null for a different host on our own scheme', () => {
      expect(parseCheckoutReturn('com.avenize.app://auth/callback?reference=leak')).toBeNull()
    })

    it('returns null for a different scheme entirely', () => {
      expect(parseCheckoutReturn('https://evil.example/checkout/return?reference=steal')).toBeNull()
    })

    it('returns null when the reference is missing or blank', () => {
      expect(parseCheckoutReturn('com.avenize.app://checkout/return')).toBeNull()
      expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=   ')).toBeNull()
    })

    it('returns null for malformed input instead of throwing', () => {
      expect(parseCheckoutReturn('not a url')).toBeNull()
      expect(parseCheckoutReturn('')).toBeNull()
    })
  })

  describe('isNativeHandoffReturn', () => {
    it('is true only for the flagged callback with a reference', () => {
      expect(isNativeHandoffReturn('?reference=avz_1&nativeReturn=1')).toBe(true)
    })

    it('is false without the flag — a web-only payment must stay in the browser', () => {
      expect(isNativeHandoffReturn('?reference=avz_1')).toBe(false)
    })

    it('is false without a reference', () => {
      expect(isNativeHandoffReturn('?nativeReturn=1')).toBe(false)
    })

    it('is false for an unrelated query string', () => {
      expect(isNativeHandoffReturn('?plan=team&billing=yearly')).toBe(false)
    })
  })

  describe('pending checkout persistence', () => {
    it('remembers the reference so a return without query params still reconciles', () => {
      rememberPendingCheckout('avz_ngn_pending')
      expect(pendingCheckout()?.reference).toBe('avz_ngn_pending')
    })

    it('expires after the TTL so a stale reference never lingers', () => {
      vi.useFakeTimers()
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'))
      rememberPendingCheckout('avz_old')
      vi.setSystemTime(new Date('2026-01-01T00:31:00Z'))
      expect(pendingCheckout()).toBeNull()
    })

    it('stays valid within the TTL', () => {
      vi.useFakeTimers()
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'))
      rememberPendingCheckout('avz_recent')
      vi.setSystemTime(new Date('2026-01-01T00:29:00Z'))
      expect(pendingCheckout()?.reference).toBe('avz_recent')
    })

    it('clears on demand once the verdict settles', () => {
      rememberPendingCheckout('avz_done')
      clearPendingCheckout()
      expect(pendingCheckout()).toBeNull()
    })

    it('survives corrupted storage without throwing', () => {
      localStorage.setItem('avenize-pending-checkout', '{not json')
      expect(pendingCheckout()).toBeNull()
    })

    it('rejects a payload missing its timestamp', () => {
      localStorage.setItem('avenize-pending-checkout', JSON.stringify({ reference: 'avz_x' }))
      expect(pendingCheckout()).toBeNull()
    })
  })
})
