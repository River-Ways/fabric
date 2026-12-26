import { describe, expect, it } from 'vitest'
import { healthAssessmentLabel, isAtRiskHealthAssessment, isVerifiedHealthAssessment } from '../../src/lib/customerHealth'

describe('customer health assessment provenance', () => {
  it('does not treat a legacy default score as a verified assessment', () => {
    const legacy = { health_score: 50, health_status: 'at_risk', health_assessment_source: 'legacy_unverified' as const }
    expect(isVerifiedHealthAssessment(legacy)).toBe(false)
    expect(isAtRiskHealthAssessment(legacy)).toBe(false)
    expect(healthAssessmentLabel(legacy.health_assessment_source)).toBe('Legacy value · unverified')
  })

  it('keeps missing health data explicitly unassessed', () => {
    const unknown = { health_score: null, health_status: 'not_assessed', health_assessment_source: 'not_assessed' as const }
    expect(isVerifiedHealthAssessment(unknown)).toBe(false)
    expect(isAtRiskHealthAssessment(unknown)).toBe(false)
    expect(healthAssessmentLabel(unknown.health_assessment_source)).toBe('Not assessed')
  })

  it('counts an explicitly assessed at-risk customer', () => {
    const assessed = { health_score: 32, health_status: 'at_risk', health_assessment_source: 'manual' as const }
    expect(isVerifiedHealthAssessment(assessed)).toBe(true)
    expect(isAtRiskHealthAssessment(assessed)).toBe(true)
  })

  it('does not treat an assessment without a score as verified', () => {
    const incomplete = { health_score: null, health_status: 'critical', health_assessment_source: 'manual' as const }
    expect(isVerifiedHealthAssessment(incomplete)).toBe(false)
    expect(isAtRiskHealthAssessment(incomplete)).toBe(false)
  })
})
