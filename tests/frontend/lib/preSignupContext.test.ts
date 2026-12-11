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
  
  it('persists optional context for OAuth round-trips in session storage only', () => {
    const context = { teamSize: '6-15', firstWin: 'sales' }
    const persistentSet = vi.spyOn(localStorage, 'setItem')
    const persistentRemove = vi.spyOn(localStorage, 'removeItem')

    expect(persistPreSignupContext(context)).toBe(true)
    expect(readPreSignupContext()).toEqual(context)
    expect(JSON.parse(sessionStorage.getItem('avenize_pre_signup') || 'null')).toEqual(context)
    expect(persistPreSignupContext(null)).toBe(true)
    expect(sessionStorage.getItem('avenize_pre_signup')).toBeNull()

    // Invite/auth tokens and pre-signup context must never be copied into
    // persistent localStorage, including the legacy onboarding keys.
    expect(persistentSet).not.toHaveBeenCalled()
    expect(persistentRemove).not.toHaveBeenCalled()
    for (const key of ['avenize_pre_signup', 'avenize_pending_invite', 'avenize_oauth_pending', 'avenize_pending_business']) {
      expect(localStorage.getItem(key)).toBeNull()
    }
  })

  it('keeps browser-storage failure non-blocking', () => {
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('storage unavailable')
    })
    expect(persistPreSignupContext({ firstWin: 'sales' })).toBe(false)
    setItem.mockRestore()
  })
})
