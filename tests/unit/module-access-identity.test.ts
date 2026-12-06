import { describe, expect, it } from 'vitest'
import { moduleAccessIdentity } from '../../src/lib/useModuleAccess'

describe('module access cache identity', () => {
  const base = ['auth-user-a', 'staff-a', 'manager', 'workspace-a'] as const

  it('keeps access decisions separate for different authenticated users in one workspace', () => {
    expect(moduleAccessIdentity(...base)).not.toBe(
      moduleAccessIdentity('auth-user-b', 'staff-b', 'staff', 'workspace-a'),
    )
  })

  it('invalidates the identity when a member role changes', () => {
    expect(moduleAccessIdentity(...base)).not.toBe(
      moduleAccessIdentity('auth-user-a', 'staff-a', 'owner', 'workspace-a'),
    )
  })

  it('invalidates the identity when the active workspace changes', () => {
    expect(moduleAccessIdentity(...base)).not.toBe(
      moduleAccessIdentity('auth-user-a', 'staff-a', 'manager', 'workspace-b'),
    )
  })

  it('does not create a cache identity until every authorization dimension is known', () => {
    expect(moduleAccessIdentity(null, 'staff-a', 'manager', 'workspace-a')).toBeNull()
    expect(moduleAccessIdentity('auth-user-a', null, 'manager', 'workspace-a')).toBeNull()
    expect(moduleAccessIdentity('auth-user-a', 'staff-a', null, 'workspace-a')).toBeNull()
    expect(moduleAccessIdentity('auth-user-a', 'staff-a', 'manager', null)).toBeNull()
  })
})
