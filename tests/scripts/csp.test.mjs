import { describe, expect, it } from 'vitest'
import { cspAllowsOrigin } from '../../scripts/lib/csp.mjs'

describe('cspAllowsOrigin', () => {
  it('accepts an exact HTTPS source origin in the requested directive', () => {
    expect(cspAllowsOrigin("default-src 'self'; script-src 'self' https://connect.facebook.net", 'script-src', 'https://connect.facebook.net')).toBe(true)
  })

  it('rejects a hostname that only contains the allowed host as a prefix', () => {
    expect(cspAllowsOrigin('script-src https://connect.facebook.net.attacker.example', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })

  it('rejects a hostname that contains the allowed host as a suffix', () => {
    expect(cspAllowsOrigin('script-src https://attacker-connect.facebook.net', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })

  it('rejects a different port or scheme', () => {
    expect(cspAllowsOrigin('script-src https://connect.facebook.net:8443', 'script-src', 'https://connect.facebook.net')).toBe(false)
    expect(cspAllowsOrigin('script-src http://connect.facebook.net', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })

  it('rejects paths and query strings appended to the host source', () => {
    expect(cspAllowsOrigin('script-src https://connect.facebook.net.evil.example/path', 'script-src', 'https://connect.facebook.net')).toBe(false)
    expect(cspAllowsOrigin('script-src https://connect.facebook.net/?redirect=evil', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })

  it('does not treat another directive as script-src', () => {
    expect(cspAllowsOrigin('img-src https://connect.facebook.net', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })

  it('rejects malformed policies and non-string inputs', () => {
    expect(cspAllowsOrigin(undefined, 'script-src', 'https://connect.facebook.net')).toBe(false)
    expect(cspAllowsOrigin('script-src https://[invalid', 'script-src', 'https://connect.facebook.net')).toBe(false)
  })
})
