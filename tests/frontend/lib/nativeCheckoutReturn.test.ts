import { describe, expect, it } from 'vitest'
import {
  isNativeCheckoutReturnUrl,
  isNativeHandoffReturn,
  isValidPaymentReference,
  nativeCheckoutReturnUrl,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return URL boundary', () => {
  it('uses one fixed Avenize custom-scheme destination with no caller-controlled query', () => {
    expect(nativeCheckoutReturnUrl()).toBe('com.avenize.app://checkout/return')
    expect(isNativeCheckoutReturnUrl('com.avenize.app://checkout/return')).toBe(true)
  })

  it('rejects custom-scheme URLs with query, fragment, or a different destination', () => {
    expect(isNativeCheckoutReturnUrl('com.avenize.app://checkout/return?reference=AVZ_123')).toBe(false)
    expect(isNativeCheckoutReturnUrl('com.avenize.app://checkout/return#next')).toBe(false)
    expect(isNativeCheckoutReturnUrl('com.avenize.app://auth/callback')).toBe(false)
    expect(isNativeCheckoutReturnUrl('https://evil.example/return')).toBe(false)
  })

  it('accepts only bounded payment-reference identifiers', () => {
    for (const value of ['AVZ_20261228_abc-123', 'txn_0123456789', 'A123']) {
      expect(isValidPaymentReference(value)).toBe(true)
    }
    for (const value of ['', 'https://evil.example', '//evil.example', 'ref?next=https://evil.example', 'x'.repeat(129), 'ref with spaces']) {
      expect(isValidPaymentReference(value)).toBe(false)
    }
  })

  it('requires a valid provider reference before the browser hands off to the native app', () => {
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=AVZ_123')).toBe(true)
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=https%3A%2F%2Fevil.example')).toBe(false)
    expect(isNativeHandoffReturn('?nativeReturn=1')).toBe(false)
  })
})
