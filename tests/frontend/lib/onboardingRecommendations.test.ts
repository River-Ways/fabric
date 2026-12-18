import { describe, expect, it } from 'vitest'
import { getRecommendedToolKeys, getVisibleOnboardingTools } from '../../../src/lib/onboardingRecommendations'

const industryDefaults = {
  retail: ['inventory', 'crm', 'finance', 'people', 'tasks'],
  services: ['crm', 'projects', 'tasks', 'finance'],
  other: ['crm', 'tasks'],
}
const tools = ['crm', 'inventory', 'finance', 'people', 'tasks', 'campaigns', 'chat', 'tickets', 'projects', 'calendar']
  .map((key) => ({ key }))

describe('onboarding tool recommendations', () => {
  it('combines industry defaults with the selected first goal', () => {
    const recommended = getRecommendedToolKeys('retail', 'sales', industryDefaults)

    expect([...recommended]).toEqual(expect.arrayContaining([
      'inventory', 'crm', 'finance', 'people', 'tasks', 'campaigns', 'chat', 'tickets',
    ]))
  })

  it('keeps manually selected tools visible when recommendations change', () => {
    const recommended = getRecommendedToolKeys('services', 'operations', industryDefaults, ['knowledge'])
    const visible = getVisibleOnboardingTools([...tools, { key: 'knowledge' }], recommended, false)

    expect(visible.map((tool) => tool.key)).toContain('knowledge')
    expect(visible.map((tool) => tool.key)).toContain('projects')
  })

  it('shows the complete catalogue only when the user asks to explore all tools', () => {
    const recommended = getRecommendedToolKeys('retail', 'finance', industryDefaults)
    const visible = getVisibleOnboardingTools(tools, recommended, true)

    expect(visible).toHaveLength(tools.length)
  })
})
