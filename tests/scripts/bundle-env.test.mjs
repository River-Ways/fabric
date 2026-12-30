import { describe, expect, it } from 'vitest'
import { hasSupabaseAnonKey } from '../../scripts/lib/bundle-env.mjs'

function legacyJwt(role = 'anon') {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url')
  return [
    encode({ alg: 'HS256', typ: 'JWT' }),
    encode({ iss: 'supabase', ref: 'abcdefghijklmnop', role, iat: 1, exp: 4102444800 }),
    'signature-placeholder',
  ].join('.')
}

describe('Supabase client-key artifact detection', () => {
  it('recognizes a modern publishable key', () => {
    expect(hasSupabaseAnonKey('const key = "sb_publishable_1234567890abcdef"')).toBe(true)
  })

  it('recognizes a modern anon key', () => {
    expect(hasSupabaseAnonKey('const key = "sb_anon_1234567890abcdef"')).toBe(true)
  })

  it('recognizes the legacy Supabase anon JWT format', () => {
    expect(hasSupabaseAnonKey(`const key = "${legacyJwt()}"`)).toBe(true)
  })

  it('rejects service-role JWTs', () => {
    expect(hasSupabaseAnonKey(`const key = "${legacyJwt('service_role')}"`)).toBe(false)
  })

  it('rejects unrelated JWTs and empty values', () => {
    expect(hasSupabaseAnonKey('const token = "eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoidXNlciJ9.signature"')).toBe(false)
    expect(hasSupabaseAnonKey('')).toBe(false)
  })
})
