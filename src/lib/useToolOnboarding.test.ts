import { describe, expect, it } from 'vitest'
import { getToolOnboardingDestination, getToolOnboardingStorageKey, sanitizeSeenTools } from './useToolOnboarding'

describe('account-scoped tool onboarding', () => {
  it('uses distinct encoded storage keys for different authenticated users', () => {
    expect(getToolOnboardingStorageKey('user-a')).not.toBe(getToolOnboardingStorageKey('user-b'))
    expect(getToolOnboardingStorageKey('user/a')).toContain('user%2Fa')
  })

  it('accepts only bounded boolean seen markers', () => {
    expect(sanitizeSeenTools({
      crm: true,
      tasks: 'true',
      chat: false,
      '': true,
      [ 'x'.repeat(101) ]: true,
    })).toEqual({ crm: true })
  })

  it('rejects arrays, null and primitive storage values', () => {
    expect(sanitizeSeenTools(null)).toEqual({})
    expect(sanitizeSeenTools([])).toEqual({})
    expect(sanitizeSeenTools('{"crm":true}')).toEqual({})
  })

  it('maps advertised coachmark actions to real workspace destinations', () => {
    expect(getToolOnboardingDestination('crm')).toBe('/app/crm')
    expect(getToolOnboardingDestination('tasks')).toBe('/app/tasks')
    expect(getToolOnboardingDestination('unknown')).toBeNull()
  })

  it('caps retained tool markers to avoid unbounded local storage payloads', () => {
    const many = Object.fromEntries(Array.from({ length: 250 }, (_, index) => [`tool-${index}`, true]))
    expect(Object.keys(sanitizeSeenTools(many))).toHaveLength(200)
  })
})
