import { describe, expect, it } from 'vitest'
import {
  isNativeHandoffReturn,
  isValidPaymentReference,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return URL boundary', () => {
  it('builds only the fixed Avenize custom-scheme destination', () => {
    const target = nativeCheckoutReturnUrl('AVZ_20261228_abc-123')
    expect(target).not.toBeNull()
    const parsed = new URL(target!)
    expect(parsed.protocol).toBe('com.avenize.app:')
    expect(parsed.host).toBe('checkout')
    expect(parsed.pathname).toBe('/return')
    expect(parsed.searchParams.get('reference')).toBe('AVZ_20261228_abc-123')
  })

  it('rejects references that could alter the destination or exceed the provider contract', () => {
    for (const value of ['', 'https://evil.example', '//evil.example', 'ref?next=https://evil.example', 'x'.repeat(129), 'ref with spaces']) {
      expect(isValidPaymentReference(value)).toBe(false)
      expect(nativeCheckoutReturnUrl(value)).toBeNull()
    }
  })

  it('accepts only the Avenize checkout callback scheme and path', () => {
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=AVZ_123')).toBe('AVZ_123')
    expect(parseCheckoutReturn('https://evil.example/return?reference=AVZ_123')).toBeNull()
    expect(parseCheckoutReturn('com.avenize.app://auth/callback?reference=AVZ_123')).toBeNull()
  })

  it('requires a valid payment reference before a browser callback is handed to the app', () => {
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=AVZ_123')).toBe(true)
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=https%3A%2F%2Fevil.example')).toBe(false)
    expect(isNativeHandoffReturn('?nativeReturn=1')).toBe(false)
  })
})
