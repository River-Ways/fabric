import { describe, expect, it } from 'vitest'
import { PUBLISHABLE_KEY } from '../../../scripts/lib/bundle-env.mjs'

describe('Supabase client-key bundle detection', () => {
  it('recognises modern publishable keys', () => {
    expect(PUBLISHABLE_KEY.test('sb_publishable_1234567890abcdef')).toBe(true)
  })

  it('recognises modern anon keys', () => {
    expect(PUBLISHABLE_KEY.test('sb_anon_1234567890abcdef')).toBe(true)
  })

  it('recognises legacy JWT anon keys', () => {
    expect(PUBLISHABLE_KEY.test('eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ0ZXN0In0.signature')).toBe(true)
  })

  it('rejects placeholder values', () => {
    expect(PUBLISHABLE_KEY.test('placeholder-anon-key')).toBe(false)
  })
})
