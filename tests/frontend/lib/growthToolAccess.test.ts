import { afterEach, beforeEach, describe, expect, it } from 'vitest'
import {
  getPendingGrowthResult,
  hasUsedAnonymousGrowthSession,
  saveAnonymousGrowthResult,
} from '../../../src/lib/growthToolAccess'
import { isSafePostLoginDestination, resolvePostLoginDestination } from '../../../src/lib/loginRedirect'

const sample = {
  toolId: 'margin',
  toolTitle: 'Profit margin',
  label: 'Profit margin',
  value: '40.0%',
  note: 'Calculated as profit divided by revenue.',
}

describe('growth tool signup gate', () => {
  beforeEach(() => localStorage.clear())
  afterEach(() => localStorage.clear())

  it('allows one anonymous result handoff and blocks a second attempt', () => {
    expect(hasUsedAnonymousGrowthSession()).toBe(false)
    expect(saveAnonymousGrowthResult(sample)).toBe(true)
    expect(hasUsedAnonymousGrowthSession()).toBe(true)
    expect(saveAnonymousGrowthResult({ ...sample, value: '50.0%' })).toBe(false)
    expect(getPendingGrowthResult()).toMatchObject(sample)
  })

  it('expires the pending result after the handoff window', () => {
    localStorage.setItem('avenize_growth_pending_result', JSON.stringify({
      ...sample,
      createdAt: 1_000,
    }))
    expect(getPendingGrowthResult(1_000 + 30 * 60 * 1000 + 1)).toBeNull()
  })

  it('rejects malformed pending result data and clears it', () => {
    localStorage.setItem('avenize_growth_pending_result', '{not-json')
    expect(getPendingGrowthResult()).toBeNull()
    expect(localStorage.getItem('avenize_growth_pending_result')).toBeNull()
  })

  it('rejects oversized result fields before storing them', () => {
    expect(saveAnonymousGrowthResult({ ...sample, note: 'x'.repeat(501) })).toBe(false)
    expect(hasUsedAnonymousGrowthSession()).toBe(false)
  })

  it('allows only the intended internal post-auth destinations', () => {
    expect(isSafePostLoginDestination('/growth/result')).toBe(true)
    expect(isSafePostLoginDestination('/growth')).toBe(true)
    expect(isSafePostLoginDestination('https://example.com')).toBe(false)
    expect(isSafePostLoginDestination('//example.com')).toBe(false)
    expect(isSafePostLoginDestination('/\\\\example.com')).toBe(false)
  })

  it('returns a member to the protected result after authentication', () => {
    expect(resolvePostLoginDestination('/growth/result', 'member')).toBe('/growth/result')
  })

  it('preserves the result destination through new-user onboarding', () => {
    expect(resolvePostLoginDestination('/growth/result', 'onboarding_required'))
      .toBe('/onboarding?returnTo=%2Fgrowth%2Fresult')
  })
})
