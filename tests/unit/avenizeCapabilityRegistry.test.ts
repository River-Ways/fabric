import { describe, expect, it } from 'vitest'
import { AVENIZE_CAPABILITIES, capabilityStatusSummary, getAvenizeCapability } from '../../src/lib/avenizeCapabilityRegistry'

describe('Avenize capability registry', () => {
  it('keeps every open-source pattern mapped to an explicit Avenize boundary', () => {
    expect(AVENIZE_CAPABILITIES.length).toBeGreaterThanOrEqual(10)
    for (const capability of AVENIZE_CAPABILITIES) {
      expect(capability.id).toBeTruthy()
      expect(capability.patterns.length).toBeGreaterThan(0)
      expect(capability.risk).toBeTruthy()
    }
  })

  it('resolves capabilities by stable id', () => {
    expect(getAvenizeCapability('business-memory')?.patterns).toContain('graphiti')
    expect(getAvenizeCapability('mcp')?.status).toBe('closed')
    expect(getAvenizeCapability('missing')).toBeUndefined()
  })

  it('produces a complete status summary', () => {
    const summary = capabilityStatusSummary()
    expect(Object.values(summary).reduce((total, count) => total + count, 0))
      .toBe(AVENIZE_CAPABILITIES.length)
  })
})
