import { describe, expect, it } from 'vitest'
import {
  clearOnboardingDraft,
  ONBOARDING_DRAFT_TTL_MS,
  readOnboardingDraft,
  saveOnboardingDraft,
  type OnboardingDraft,
} from './onboardingDraft'

function memoryStorage() {
  const values = new Map<string, string>()
  return {
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => { values.set(key, value) },
    removeItem: (key: string) => { values.delete(key) },
    values,
  }
}

const draft: OnboardingDraft = {
  step: 3,
  businessName: 'Northstar Repairs',
  fullName: 'Ada Example',
  jobTitle: 'Founder',
  industry: 'services',
  firstWin: 'operations',
  selectedColorId: 'slate',
  selectedTools: ['crm', 'projects', 'tasks'],
}

describe('account-scoped onboarding drafts', () => {
  it('round-trips setup progress for the same account', () => {
    const storage = memoryStorage()
    saveOnboardingDraft('user-a', draft, storage, 1000)
    expect(readOnboardingDraft('user-a', storage, 1001)).toEqual(draft)
    expect(readOnboardingDraft('user-b', storage, 1001)).toBeNull()
  })

  it('rejects expired, future-dated and unsupported drafts', () => {
    const storage = memoryStorage()
    saveOnboardingDraft('user-a', draft, storage, 1000)
    expect(readOnboardingDraft('user-a', storage, 1000 + ONBOARDING_DRAFT_TTL_MS + 1)).toBeNull()
    storage.setItem('avenize_onboarding_draft_v1:user-a', JSON.stringify({ ...draft, version: 1, savedAt: 2000 }))
    expect(readOnboardingDraft('user-a', storage, 1999)).toBeNull()
    storage.setItem('avenize_onboarding_draft_v1:user-a', JSON.stringify({ ...draft, version: 99, savedAt: 1000 }))
    expect(readOnboardingDraft('user-a', storage, 1001)).toBeNull()
  })

  it('sanitizes corrupt fields and bounds user-controlled values', () => {
    const storage = memoryStorage()
    storage.setItem('avenize_onboarding_draft_v1:user-a', JSON.stringify({
      version: 1, savedAt: 1000, step: 2, businessName: 'B'.repeat(300),
      fullName: 42, jobTitle: 'Owner', industry: 'services',
      selectedColorId: 'neon', selectedTools: ['crm', 'crm', 'made-up-admin-tool', 4, 'x'.repeat(200)],
    }))
    expect(readOnboardingDraft('user-a', storage, 1001)).toEqual({
      step: 2, businessName: 'B'.repeat(160), fullName: '', jobTitle: 'Owner',
      industry: 'services', selectedColorId: null, selectedTools: ['crm'],
    })
  })

  it('preserves an explicitly cleared first-win goal', () => {
    const storage = memoryStorage()
    storage.setItem('avenize_onboarding_draft_v1:user-a', JSON.stringify({
      ...draft, firstWin: null, version: 1, savedAt: 1000,
    }))
    expect(readOnboardingDraft('user-a', storage, 1001)?.firstWin).toBeNull()
  })

  it('clears a completed draft without affecting another account', () => {
    const storage = memoryStorage()
    saveOnboardingDraft('user-a', draft, storage, 1000)
    saveOnboardingDraft('user-b', draft, storage, 1000)
    clearOnboardingDraft('user-a', storage)
    expect(readOnboardingDraft('user-a', storage, 1001)).toBeNull()
    expect(readOnboardingDraft('user-b', storage, 1001)).toEqual(draft)
  })

  it('does nothing when there is no authenticated account or storage', () => {
    const storage = memoryStorage()
    saveOnboardingDraft(null, draft, storage)
    saveOnboardingDraft('user-a', draft, null)
    expect(storage.values.size).toBe(0)
    expect(readOnboardingDraft(null, storage)).toBeNull()
  })

  it('fails open when browser storage is blocked or throws', () => {
    const brokenStorage = {
      getItem: () => { throw new Error('blocked') },
      setItem: () => { throw new Error('blocked') },
      removeItem: () => { throw new Error('blocked') },
    }
    expect(() => saveOnboardingDraft('user-a', draft, brokenStorage)).not.toThrow()
    expect(readOnboardingDraft('user-a', brokenStorage)).toBeNull()
    expect(() => clearOnboardingDraft('user-a', brokenStorage)).not.toThrow()
  })
})
