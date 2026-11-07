import { describe, expect, it } from 'vitest'
import { needsMfaStepUp } from '../../../src/lib/nativeMfa'

describe('native Supabase MFA assurance', () => {
  it('requires a challenge when a verified factor can raise aal1 to aal2', () => {
    expect(needsMfaStepUp('aal1', 'aal2')).toBe(true)
  })

  it('does not block users who have no enrolled factor', () => {
    expect(needsMfaStepUp('aal1', 'aal1')).toBe(false)
  })

  it('does not challenge a session already verified at aal2', () => {
    expect(needsMfaStepUp('aal2', 'aal2')).toBe(false)
  })

  it('fails closed for an unknown current level when aal2 is required', () => {
    expect(needsMfaStepUp(null, 'aal2')).toBe(true)
  })
})
