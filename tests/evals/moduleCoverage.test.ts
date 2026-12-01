import { describe, expect, it } from 'vitest'
import inventory from '../../../scripts/evals/module-coverage.json'

describe('Avenize module evaluation inventory', () => {
  it('covers all 26 declared module evaluation targets', () => {
    expect(inventory.modules).toHaveLength(26)
    expect(new Set(inventory.modules.map(module => module.key)).size).toBe(26)
  })

  it('does not mistake source inventory for feature completion', () => {
    for (const module of inventory.modules) {
      expect(module.status).toBe('NOT_EVALUATED')
      expect(module.journey.length).toBeGreaterThan(20)
      expect(module.checks.length).toBeGreaterThanOrEqual(4)
      expect(module.page).toMatch(/^src\/pages\/.+\.tsx$/)
      expect(module.route).toBeTruthy()
    }
  })

  it('defines evidence dimensions for every module', () => {
    for (const module of inventory.modules) {
      expect(module.checks).toContain('tenant isolation')
    }
  })
})
