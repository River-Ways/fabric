import { describe, expect, it } from 'vitest'
import { intersectEntitledToolsWithRoles, type ToolRoleAssignment } from './toolAccessPolicy'

describe('intersectEntitledToolsWithRoles', () => {
  it('keeps plan-entitled tools when no functional roles are assigned', () => {
    expect(intersectEntitledToolsWithRoles(['dashboard', 'crm'], []))
      .toEqual(['dashboard', 'crm'])
  })

  it('only exposes tools present in both plan and assigned roles', () => {
    const assignments: ToolRoleAssignment[] = [{
      functional_roles: [{
        functional_role_tools: [{ tool_key: 'projects' }, { tool_key: 'finance' }],
      }],
    }]

    expect(intersectEntitledToolsWithRoles(['dashboard', 'projects'], assignments))
      .toEqual(['projects'])
  })

  it('does not allow a functional role to expand plan entitlements', () => {
    const assignments: ToolRoleAssignment[] = [{
      functional_roles: [{
        functional_role_tools: [{ tool_key: 'finance' }, { tool_key: 'crm' }],
      }],
    }]

    expect(intersectEntitledToolsWithRoles(['dashboard', 'crm'], assignments))
      .toEqual(['crm'])
  })

  it('combines multiple functional roles without escaping the plan set', () => {
    const assignments: ToolRoleAssignment[] = [
      { functional_roles: [{ functional_role_tools: [{ tool_key: 'projects' }] }] },
      { functional_roles: [{ functional_role_tools: [{ tool_key: 'crm' }, { tool_key: 'finance' }] }] },
    ]

    expect(intersectEntitledToolsWithRoles(['crm', 'projects'], assignments))
      .toEqual(['crm', 'projects'])
  })

  it('returns no tools when roles are assigned but none grant a plan-entitled tool', () => {
    const assignments: ToolRoleAssignment[] = [{
      functional_roles: [{ functional_role_tools: [{ tool_key: 'finance' }] }],
    }]

    expect(intersectEntitledToolsWithRoles(['dashboard', 'crm'], assignments))
      .toEqual([])
  })

  it('fails closed for an assigned role with no tool mappings', () => {
    const assignments: ToolRoleAssignment[] = [{ functional_roles: [{}] }]

    expect(intersectEntitledToolsWithRoles(['dashboard', 'crm'], assignments))
      .toEqual([])
  })
})
