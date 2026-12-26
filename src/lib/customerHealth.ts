export type CustomerHealthSource = 'not_assessed' | 'legacy_unverified' | 'manual'

export interface CustomerHealthAssessment {
  health_score: number | null
  health_status: string
  health_assessment_source: CustomerHealthSource
}

export function isVerifiedHealthAssessment(account: CustomerHealthAssessment): boolean {
  return account.health_assessment_source === 'manual'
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
    case 'legacy_unverified': return 'Legacy value · unverified'
    default: return 'Not assessed'
  }
}
