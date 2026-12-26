import { describe, expect, it } from 'vitest'
import { getFirstWinGuidance } from '../../../src/lib/firstWinGuidance'

describe('first-win guidance', () => {
  it.each([
    ['visibility', 'reports', '/app/reports'],
    ['sales', 'crm', '/app/crm'],
    ['operations', 'projects', '/app/projects'],
    ['finance', 'finance', '/app/finance'],
    ['people', 'people', '/app/people'],
  ])('maps %s to its existing authorized tool route', (priority, tool, route) => {
    expect(getFirstWinGuidance(priority)).toMatchObject({ tool, to: route })
  })

  it('does not invent guidance for unknown or missing priorities', () => {
    expect(getFirstWinGuidance('unknown')).toBeUndefined()
    expect(getFirstWinGuidance(null)).toBeUndefined()
  })
})
