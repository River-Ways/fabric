import { describe, expect, it } from 'vitest'
import {
  selectAccessibleModulesState,
  selectModuleAccessState,
} from './useModuleAccess'

describe('selectModuleAccessState', () => {
  it('fails closed while a new business/module access check is unresolved', () => {
    const previous = {
      key: 'business-a:reports',
      access: { can_access: true, entitled: true, ready: true },
      loading: false,
    }

    expect(selectModuleAccessState(previous, 'business-b:reports', true)).toEqual({
      access: { can_access: false, entitled: false, ready: false },
      loading: true,
    })
  })

  it('fails closed when the active module changes within the same business', () => {
    const previous = {
      key: 'business-a:reports',
      access: { can_access: true, entitled: true, ready: true },
      loading: false,
    }

    expect(selectModuleAccessState(previous, 'business-a:finance', true)).toEqual({
      access: { can_access: false, entitled: false, ready: false },
      loading: true,
    })
  })

  it('returns the resolved result only for its matching context', () => {
    const current = {
      key: 'business-a:reports',
      access: { can_access: true, entitled: true, ready: true },
      loading: false,
    }

    expect(selectModuleAccessState(current, 'business-a:reports', true)).toEqual({
      access: { can_access: true, entitled: true, ready: true },
      loading: false,
    })
  })

  it('closes access when there is no active business', () => {
    const previous = {
      key: 'business-a:reports',
      access: { can_access: true, entitled: true, ready: true },
      loading: false,
    }

    expect(selectModuleAccessState(previous, '', false)).toEqual({
      access: { can_access: false, entitled: false, ready: false },
      loading: false,
    })
  })
})

describe('selectAccessibleModulesState', () => {
  it('does not expose the previous business module set during a switch', () => {
    const previous = {
      businessId: 'business-a',
      modules: new Set(['reports', 'finance']),
      loading: false,
    }

    const result = selectAccessibleModulesState(previous, 'business-b')
    expect(result.modules.size).toBe(0)
    expect(result.loading).toBe(true)
  })

  it('returns modules only for the matching business', () => {
    const current = {
      businessId: 'business-a',
      modules: new Set(['reports']),
      loading: false,
    }

    expect(selectAccessibleModulesState(current, 'business-a')).toEqual({
      modules: new Set(['reports']),
      loading: false,
    })
  })
})
