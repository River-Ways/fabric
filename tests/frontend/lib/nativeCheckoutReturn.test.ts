import { describe, expect, it } from 'vitest'
import {
  getNativeHandoffReference,
  isNativeHandoffReturn,
  isValidCheckoutReference,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return validation', () => {
  it('accepts opaque provider references without URL syntax', () => {
    expect(isValidCheckoutReference('paystack_Abc-123.45')).toBe(true)
    expect(getNativeHandoffReference('?nativeReturn=1&reference=paystack_Abc-123.45')).toBe('paystack_Abc-123.45')
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=paystack_Abc-123.45')).toBe(true)
  })

  it.each([
    'https://attacker.example',
    'javascript:alert(1)',
    '//attacker.example',
    '../auth/callback',
    'contains space',
    'contains/slash',
    '',
  ])('rejects unsafe checkout reference %s', (reference) => {
    expect(isValidCheckoutReference(reference)).toBe(false)
    expect(() => nativeCheckoutReturnUrl(reference)).toThrow('Invalid checkout reference')
  })

  it('rejects duplicate or missing handoff parameters', () => {
    expect(getNativeHandoffReference('?nativeReturn=1&reference=good&reference=evil')).toBeNull()
    expect(getNativeHandoffReference('?nativeReturn=1&nativeReturn=1&reference=good')).toBeNull()
    expect(getNativeHandoffReference('?reference=good')).toBeNull()
  })

  it('builds and parses only the fixed custom-scheme destination', () => {
    const value = nativeCheckoutReturnUrl('paystack_Abc-123')
    expect(value).toBe('com.avenize.app://checkout/return?reference=paystack_Abc-123')
    expect(parseCheckoutReturn(value)).toBe('paystack_Abc-123')
    expect(parseCheckoutReturn('https://attacker.example/checkout/return?reference=paystack_Abc-123')).toBeNull()
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=good&reference=evil')).toBeNull()
  })
})
