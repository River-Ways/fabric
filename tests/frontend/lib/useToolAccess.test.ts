import { describe, expect, it } from 'vitest'
import {
  hasResolvedToolAccess,
  resolveAccessibleTools,
  type RoleToolAssignment,
} from '../../../src/lib/toolAccessResolution'

type ToolKey = 'dashboard' | 'crm' | 'tasks' | 'finance'

describe('functional tool access resolution', () => {
  const planTools = new Set<ToolKey>(['dashboard', 'crm', 'tasks'])

  it('uses plan entitlements when no functional role is assigned', () => {
    expect(resolveAccessibleTools(planTools, [])).toEqual(['dashboard', 'crm', 'tasks'])
  })

  it('intersects functional-role grants with plan entitlements', () => {
    const assignments: RoleToolAssignment[] = [{
      functional_roles: [{
        functional_role_tools: [
          { tool_key: 'crm' },
          { tool_key: 'finance' },
        ],
      }],
    }]

    expect(resolveAccessibleTools(planTools, assignments)).toEqual(['crm'])
    expect(hasResolvedToolAccess('crm', planTools, assignments)).toBe(true)
    expect(hasResolvedToolAccess('finance', planTools, assignments)).toBe(false)
  })

  it('does not let a functional role grant a tool excluded by the plan', () => {
    const assignments: RoleToolAssignment[] = [{
      functional_roles: [{ functional_role_tools: [{ tool_key: 'finance' }] }],
    }]

    expect(resolveAccessibleTools(planTools, assignments)).toEqual([])
    expect(hasResolvedToolAccess('finance', planTools, assignments)).toBe(false)
  })

  it('fails closed when role access could not be loaded', () => {
    expect(resolveAccessibleTools(planTools, null)).toEqual([])
    expect(hasResolvedToolAccess('crm', planTools, null)).toBe(false)
  })

  it('does not treat an assigned role with no tool grants as an unassigned role', () => {
    const assignments: RoleToolAssignment[] = [{ functional_roles: [] }]
    expect(resolveAccessibleTools(planTools, assignments)).toEqual([])
  })
})
