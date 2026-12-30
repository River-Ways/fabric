import { describe, expect, it } from 'vitest'
import {
  getNativeHandoffProvider,
  getNativeHandoffReference,
  isNativeHandoffReturn,
  isValidCheckoutReference,
  nativeCheckoutReturnPath,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return validation', () => {
  it('accepts opaque provider references without URL syntax', () => {
    expect(isValidCheckoutReference('paystack_Abc-123.45')).toBe(true)
    expect(getNativeHandoffReference('?nativeReturn=1&reference=paystack_Abc-123.45')).toBe('paystack_Abc-123.45')
    expect(getNativeHandoffProvider('?nativeReturn=1&reference=paystack_Abc-123.45')).toBe('paystack')
    expect(getNativeHandoffProvider('?nativeReturn=1&reference=txn&provider=paddle')).toBe('paddle')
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
    expect(getNativeHandoffProvider('?provider=paddle&provider=paystack')).toBeNull()
    expect(getNativeHandoffProvider('?provider=unknown')).toBeNull()
  })

  it('builds and parses only the fixed custom-scheme destination', () => {
    const value = nativeCheckoutReturnUrl('paystack_Abc-123')
    expect(value).toBe('com.avenize.app://checkout/return?reference=paystack_Abc-123')
    expect(parseCheckoutReturn(value)).toBe('paystack_Abc-123')
    expect(nativeCheckoutReturnPath(value)).toBe('/app/subscription?provider=paystack&reference=paystack_Abc-123')
    const paddle = nativeCheckoutReturnUrl('txn_123', 'paddle')
    expect(paddle).toBe('com.avenize.app://checkout/return?reference=txn_123&provider=paddle')
    expect(nativeCheckoutReturnPath(paddle)).toBe('/app/subscription?provider=paddle&reference=txn_123')
    expect(parseCheckoutReturn('https://attacker.example/checkout/return?reference=paystack_Abc-123')).toBeNull()
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=good&reference=evil')).toBeNull()
    expect(nativeCheckoutReturnPath('com.avenize.app://checkout/return?reference=txn&provider=evil')).toBeNull()
    expect(nativeCheckoutReturnPath('com.avenize.app://checkout/return?reference=txn&provider=paddle&provider=paystack')).toBeNull()
    expect(nativeCheckoutReturnPath('com.avenize.app://checkout/return?reference=txn&unexpected=1')).toBeNull()
    expect(nativeCheckoutReturnPath('com.avenize.app://checkout/return?reference=txn#unexpected')).toBeNull()
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=txn&provider=unknown')).toBe(false)
  })
})
