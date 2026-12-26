import { describe, expect, it } from 'vitest'
import {
  canAccessTool,
  resolveAccessibleTools,
  type ToolKey,
} from './useToolAccess'

const planTools = new Set<ToolKey>(['dashboard', 'tasks', 'crm'])

describe('tool access policy', () => {
  it('preserves plan defaults only when no functional role is assigned', () => {
    expect(resolveAccessibleTools(planTools, {
      assigned: false,
      tools: new Set(),
    })).toEqual(['dashboard', 'tasks', 'crm'])
  })

  it('limits assigned-role access to the intersection with plan entitlements', () => {
    expect(resolveAccessibleTools(planTools, {
      assigned: true,
      tools: new Set(['tasks', 'finance']),
    })).toEqual(['tasks'])
  })

  it('denies a plan-entitled tool that the assigned role does not grant', () => {
    expect(canAccessTool('crm', planTools, {
      assigned: true,
      tools: new Set(['tasks']),
    })).toBe(false)
  })

  it('denies a role-granted tool that the business plan does not include', () => {
    expect(canAccessTool('finance', planTools, {
      assigned: true,
      tools: new Set(['finance']),
    })).toBe(false)
  })

  it('allows a tool granted by both the plan and assigned role', () => {
    expect(canAccessTool('tasks', planTools, {
      assigned: true,
      tools: new Set(['tasks']),
    })).toBe(true)
  })

  it('denies all tools when an assigned role has no tool grants', () => {
    expect(resolveAccessibleTools(planTools, {
      assigned: true,
      tools: new Set(),
    })).toEqual([])
  })
})
