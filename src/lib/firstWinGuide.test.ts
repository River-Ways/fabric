import { describe, expect, it } from 'vitest'
import { getFirstWinGuide, getFirstWinPresentation } from './firstWinGuide'

describe('first-win guidance', () => {
  it.each([
    ['visibility', '/app/reports', 'reports', 'reports'],
    ['sales', '/app/leads', 'crm', 'crm'],
    ['operations', '/app/tasks', 'tasks', 'tasks'],
    ['finance', '/app/finance', 'finance', 'finance'],
    ['people', '/app/people', 'people', 'hr'],
   ] as const)('maps %s to a concrete first action', (key, destination, requiredTool, requiredModule) => {
    const guide = getFirstWinGuide(key)
    expect(guide?.destination).toBe(destination)
    expect(guide?.requiredTool).toBe(requiredTool)
    expect(guide?.requiredModule).toBe(requiredModule)
  })

  it('does not invent a guide for missing or unknown goals', () => {
    expect(getFirstWinGuide(null)).toBeNull()
    expect(getFirstWinGuide('unknown')).toBeNull()
  })

  it('falls back to the business overview when the required tool is unavailable', () => {
    const guide = getFirstWinGuide('sales')!
    expect(getFirstWinPresentation(guide, false)).toEqual({
      description: 'This area is not currently active in your workspace. Start with your business overview, or ask an administrator about access.',
      actionLabel: 'Open business overview',
      destination: '/app',
    })
  })
})
