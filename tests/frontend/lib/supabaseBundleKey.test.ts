import { describe, expect, it } from 'vitest'
import { isPublishableKey } from '../../../scripts/lib/bundle-env.mjs'

function legacyJwt(role: string) {
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url')
  const payload = Buffer.from(JSON.stringify({ role })).toString('base64url')
  return `${header}.${payload}.signature`
}

describe('Supabase browser bundle key contract', () => {
  it('accepts modern publishable and anon keys', () => {
    expect(isPublishableKey('sb_publishable_123456789012')).toBe(true)
    expect(isPublishableKey('sb_anon_123456789012')).toBe(true)
  })

  it('accepts a legacy anon JWT', () => {
    expect(isPublishableKey(legacyJwt('anon'))).toBe(true)
  })

  it('rejects a legacy service_role JWT', () => {
    expect(isPublishableKey(legacyJwt('service_role'))).toBe(false)
  })

  it('rejects malformed JWT-shaped values', () => {
    expect(isPublishableKey('eyJhbGci.eyJyb2xl.signature')).toBe(false)
  })
})
