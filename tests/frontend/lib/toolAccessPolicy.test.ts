import { describe, expect, it } from 'vitest'
import { collectFunctionalRoleTools, resolvePlanRoleTools } from '../../../src/lib/toolAccessPolicy'

describe('plan and functional-role tool access', () => {
  it('keeps the plan as the ceiling when a role grants additional tools', () => {
    const plan = new Set(['dashboard', 'crm'])
    const role = new Set(['crm', 'payroll'])

    expect(resolvePlanRoleTools(plan, role)).toEqual(['crm'])
  })

  it('falls back to plan tools only when no functional roles are assigned', () => {
    const plan = new Set(['dashboard', 'crm'])

    expect(resolvePlanRoleTools(plan, null)).toEqual(['dashboard', 'crm'])
  })

  it('returns no tools when an assigned role grants no tools', () => {
    const plan = new Set(['dashboard', 'crm'])

    expect(resolvePlanRoleTools(plan, new Set())).toEqual([])
  })

  it('reads PostgREST many-to-one functional role relations returned as objects', () => {
    const allowed = collectFunctionalRoleTools([
      { functional_roles: { functional_role_tools: [{ tool_key: 'crm' }, { tool_key: 'reports' }] } },
    ])
    expect([...allowed]).toEqual(['crm', 'reports'])
  })

  it('also accepts array-shaped nested relations and ignores malformed tool keys', () => {
    const allowed = collectFunctionalRoleTools([
      { functional_roles: [{ functional_role_tools: [{ tool_key: 'inventory' }, { tool_key: null }] }] },
    ])
    expect([...allowed]).toEqual(['inventory'])
  })

  it('returns no tools when the plan grants none, even if a role grants tools', () => {
    expect(resolvePlanRoleTools(new Set<string>(), new Set(['crm']))).toEqual([])
  })
})
