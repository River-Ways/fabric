import { describe, expect, it } from 'vitest'
import {
  NATIVE_CHECKOUT_HOST,
  NATIVE_CHECKOUT_PATH,
  NATIVE_CHECKOUT_SCHEME,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return URL', () => {
  it('round-trips an opaque reference without changing the fixed destination', () => {
    const reference = 'paystack ref/with+reserved?chars'
    const target = new URL(nativeCheckoutReturnUrl(reference))

    expect(target.protocol).toBe(`${NATIVE_CHECKOUT_SCHEME}:`)
    expect(target.host).toBe(NATIVE_CHECKOUT_HOST)
    expect(target.pathname).toBe(NATIVE_CHECKOUT_PATH)
    expect(parseCheckoutReturn(target.href)).toBe(reference)
  })

  it.each([
    'https://attacker.example/return?reference=abc',
    'javascript:alert(1)',
    'com.avenize.app://attacker/return?reference=abc',
    'com.avenize.app://checkout/other?reference=abc',
    'com.avenize.app://checkout/return',
  ])('rejects untrusted or incomplete destination %s', value => {
    expect(parseCheckoutReturn(value)).toBeNull()
  })
})
