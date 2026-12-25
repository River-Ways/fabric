import { describe, expect, it } from 'vitest'
import {
  isNativeHandoffReturn,
  isSafeProviderReference,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return boundary', () => {
  it('accepts only bounded provider reference characters', () => {
    expect(isSafeProviderReference('pay_123-ABC')).toBe(true)
    expect(isSafeProviderReference('javascript:alert(1)')).toBe(false)
    expect(isSafeProviderReference('x'.repeat(129))).toBe(false)
    expect(isSafeProviderReference(null)).toBe(false)
  })

  it('builds only the fixed Avenize checkout deep link', () => {
    expect(nativeCheckoutReturnUrl('pay_123-ABC')).toBe(
      'com.avenize.app://checkout/return?reference=pay_123-ABC',
    )
    expect(() => nativeCheckoutReturnUrl('https://attacker.example')).toThrow('Invalid payment reference')
  })

  it('rejects malformed handoff query values', () => {
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=pay_123')).toBe(true)
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=javascript%3Aalert(1)')).toBe(false)
  })

  it('parses only the Avenize checkout callback origin and path', () => {
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=pay_123')).toBe('pay_123')
    expect(parseCheckoutReturn('https://attacker.example/return?reference=pay_123')).toBe(null)
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=javascript%3Aalert(1)')).toBe(null)
  })
})
