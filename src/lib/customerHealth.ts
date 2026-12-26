export type CustomerHealthSource = 'not_assessed' | 'legacy_unverified' | 'manual' | 'evidence_derived'

export interface CustomerHealthAssessment {
  health_score: number | null
  health_status: string
  health_assessment_source: CustomerHealthSource
}

export function isVerifiedHealthAssessment(account: CustomerHealthAssessment): boolean {
  return (account.health_assessment_source === 'manual' || account.health_assessment_source === 'evidence_derived')
    && account.health_score !== null
    && Number.isFinite(account.health_score)
}

export function isAtRiskHealthAssessment(account: CustomerHealthAssessment): boolean {
  return isVerifiedHealthAssessment(account)
    && (account.health_status === 'at_risk' || account.health_status === 'critical')
}

export function healthAssessmentLabel(source: CustomerHealthSource): string {
  switch (source) {
    case 'manual': return 'Manual assessment'
    case 'evidence_derived': return 'Evidence-derived assessment'
    case 'legacy_unverified': return 'Legacy value · unverified'
    default: return 'Not assessed'
  }
}
