import { describe, expect, it } from 'vitest'
import {
  NATIVE_CHECKOUT_HOST,
  NATIVE_CHECKOUT_PATH,
  NATIVE_CHECKOUT_SCHEME,
  isNativeHandoffReturn,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from './nativeCheckoutReturn'

describe('native checkout return boundary', () => {
  it('builds a fixed app scheme, host and path while encoding the opaque reference', () => {
    const reference = 'avenize_ref-123 /?&'
    const target = new URL(nativeCheckoutReturnUrl(reference))

    expect(target.protocol).toBe(`${NATIVE_CHECKOUT_SCHEME}:`)
    expect(target.host).toBe(NATIVE_CHECKOUT_HOST)
    expect(target.pathname).toBe(NATIVE_CHECKOUT_PATH)
    expect(target.searchParams.get('reference')).toBe(reference)
    expect(parseCheckoutReturn(target.href)).toBe(reference)
  })

  it.each([
    'https://attacker.example/return?reference=abc',
    'com.avenize.app://attacker/return?reference=abc',
    'com.avenize.app://checkout/other?reference=abc',
    'com.avenize.app://checkout/return/extra?reference=abc',
  ])('rejects a non-canonical navigation target: %s', (target) => {
    expect(parseCheckoutReturn(target)).toBeNull()
  })

  it('requires the native-return flag and an opaque reference', () => {
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=ref-123')).toBe(true)
    expect(isNativeHandoffReturn('?nativeReturn=1')).toBe(false)
    expect(isNativeHandoffReturn('?reference=ref-123')).toBe(false)
    expect(isNativeHandoffReturn('?nativeReturn=0&reference=ref-123')).toBe(false)
  })
})
