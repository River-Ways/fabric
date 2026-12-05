import { describe, expect, it } from 'vitest'
import { isToolActiveForUser, resolveAuthorizedTools } from '../../../src/lib/toolAccessPolicy'
import type { ToolKey } from '../../../src/lib/toolRegistry'

describe('workspace tool access boundaries', () => {
  const planTools = ['dashboard', 'crm', 'finance'] as ToolKey[]

  it('lets owners bypass functional-role filtering without bypassing the business plan', () => {
    expect(resolveAuthorizedTools(planTools, ['inventory'], true, true)).toEqual(planTools)
    expect(resolveAuthorizedTools(['dashboard', 'crm'] as ToolKey[], ['inventory'], true, true))
      .toEqual(['dashboard', 'crm'])
  })

  it('intersects assigned role tools with plan entitlements', () => {
    expect(resolveAuthorizedTools(planTools, ['crm', 'projects'], true, false))
      .toEqual(['crm'])
  })

  it('retains plan-enabled tools when no functional roles have been assigned', () => {
    expect(resolveAuthorizedTools(planTools, [], false, false)).toEqual(planTools)
  })

  it('does not grant plan tools when a role exists but has no tool grants', () => {
    expect(resolveAuthorizedTools(planTools, [], true, false)).toEqual([])
  })

  it('does not let personal selection grant a tool outside authorised access', () => {
    expect(isToolActiveForUser('inventory', ['dashboard', 'crm'], ['inventory'], true)).toBe(false)
  })

  it('allows users to hide authorised tools from their personal navigation', () => {
    expect(isToolActiveForUser('finance', planTools, ['dashboard', 'crm'], true)).toBe(false)
  })

  it('keeps authorised tools visible before setup or when no personal selection exists', () => {
    expect(isToolActiveForUser('finance', planTools, [], false)).toBe(true)
    expect(isToolActiveForUser('finance', planTools, [], true)).toBe(true)
  })
})
