import { describe, expect, it } from 'vitest'
import { cspAllowsOrigin, cspContainsOrigin } from '../../scripts/lib/csp.mjs'

describe('CSP exact-origin matching', () => {
  it('rejects hostnames that only contain an allowed origin as a substring', () => {
    const expected = 'https://connect.facebook.net'
    expect(cspAllowsOrigin("script-src 'self' https://connect.facebook.net", 'script-src', expected)).toBe(true)
    for (const source of [
      'https://connect.facebook.net.evil.test',
      'https://evil-connect.facebook.net',
      'https://evil.test/connect.facebook.net',
      'https://evil.test/?next=https://connect.facebook.net',
    ]) {
      expect(cspAllowsOrigin(`script-src ${source}`, 'script-src', expected)).toBe(false)
    }
  })
})

describe('CSP forbidden-origin detection', () => {
  it('detects path-scoped exact origins without matching substring lookalikes', () => {
    const expected = 'https://www.googletagmanager.com'
    expect(cspContainsOrigin('script-src https://www.googletagmanager.com/gtm.js', 'script-src', expected)).toBe(true)
    expect(cspContainsOrigin('script-src https://www.googletagmanager.com.evil.test', 'script-src', expected)).toBe(false)
    expect(cspContainsOrigin('script-src https://evil.test/https://www.googletagmanager.com', 'script-src', expected)).toBe(false)
  })
})
