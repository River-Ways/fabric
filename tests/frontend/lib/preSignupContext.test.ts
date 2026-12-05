import { describe, expect, it, vi } from 'vitest'
import { mergePreSignupContext, readPreSignupContext, persistPreSignupContext } from '../../../src/lib/preSignupContext'

describe('pre-signup context', () => {
  it('merges team size and first priority while preserving industry', () => {
    expect(mergePreSignupContext(
      { industry: 'professional_services', capturedAt: 'old' },
      { teamSize: '6-15', firstWin: 'sales' },
      '2026-12-04T12:00:00.000Z',
    )).toEqual({
      industry: 'professional_services',
      teamSize: '6-15',
      firstWin: 'sales',
      capturedAt: '2026-12-04T12:00:00.000Z',
    })
  })

  it('keeps existing optional context when the visitor skips the questions', () => {
    expect(mergePreSignupContext(
      { industry: 'services', teamSize: '1-5', firstWin: 'finance' },
      undefined,
      '2026-12-04T12:00:00.000Z',
    )).toEqual({
      industry: 'services',
      teamSize: '1-5',
      firstWin: 'finance',
      capturedAt: '2026-12-04T12:00:00.000Z',
    })
  })
  
  it('persists optional context for OAuth round-trips and clears it after use', () => {
    const context = { teamSize: '6-15', firstWin: 'sales' }
    expect(persistPreSignupContext(context)).toBe(true)
    expect(readPreSignupContext()).toEqual(context)
    expect(JSON.parse(sessionStorage.getItem('avenize_pre_signup') || 'null')).toEqual(context)
    expect(persistPreSignupContext(null)).toBe(true)
    expect(sessionStorage.getItem('avenize_pre_signup')).toBeNull()
    expect(localStorage.getItem('avenize_pre_signup')).toBeNull()
  })

  it('keeps browser-storage failure non-blocking', () => {
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('storage unavailable')
    })
    expect(persistPreSignupContext({ firstWin: 'sales' })).toBe(false)
    setItem.mockRestore()
  })
})
