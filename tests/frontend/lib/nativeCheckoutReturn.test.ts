import { describe, expect, it } from 'vitest'
import {
  isNativeHandoffReturn,
  isSafeCheckoutReference,
  nativeCheckoutReturnUrl,
  parseCheckoutReturn,
} from '../../../src/lib/nativeCheckoutReturn'

describe('native checkout return URL validation', () => {
  const validReference = 'avz_ngn_1234567890abcdef1234567890abcdef'

  it('accepts only opaque provider references with a safe character set', () => {
    expect(isSafeCheckoutReference(validReference)).toBe(true)
    expect(isSafeCheckoutReference('https://attacker.example')).toBe(false)
    expect(isSafeCheckoutReference('//attacker.example')).toBe(false)
    expect(isSafeCheckoutReference('abc?next=https://attacker.example')).toBe(false)
    expect(isSafeCheckoutReference('')).toBe(false)
  })

  it('hands off only a validated reference to the fixed native app origin', () => {
    expect(isNativeHandoffReturn(`?nativeReturn=1&reference=${validReference}`)).toBe(true)
    expect(isNativeHandoffReturn('?nativeReturn=1&reference=https%3A%2F%2Fattacker.example')).toBe(false)
    expect(nativeCheckoutReturnUrl(validReference)).toBe(
      `com.avenize.app://checkout/return?reference=${validReference}`,
    )
    expect(() => nativeCheckoutReturnUrl('https://attacker.example')).toThrow('Invalid checkout reference')
  })

  it('rejects malformed references parsed from a custom-scheme URL', () => {
    expect(parseCheckoutReturn(`com.avenize.app://checkout/return?reference=${validReference}`)).toBe(validReference)
    expect(parseCheckoutReturn('com.avenize.app://checkout/return?reference=https%3A%2F%2Fattacker.example')).toBeNull()
    expect(parseCheckoutReturn('https://attacker.example/')).toBeNull()
  })
})
