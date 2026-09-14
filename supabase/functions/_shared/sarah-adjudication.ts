import type { SarahPlan } from './sarah-orchestrator.ts'
import type { SarahSpecialistResult } from './sarah-specialist-runtime.ts'

export type SarahAdjudication = {
  status: 'verified' | 'partially_verified' | 'blocked'
  answer: string
  claims: string[]
  evidence: SarahSpecialistResult['evidence']
  limitations: string[]
  verification: string
}

export function adjudicateSarahEvidence(plan: SarahPlan, result: SarahSpecialistResult): SarahAdjudication {
  const delegate = plan.nodes.find(node => node.id === 'delegate')
  const verification = delegate?.verification ?? 'specialist returns evidence for every material claim'
  const materialEvidence = result.evidence.filter(item => item.source && item.metric && item.observedAt)
  const limitations = [...result.limitations]
  const claims = result.findings.filter(Boolean)

  if (materialEvidence.length === 0 || !result.verified) {
    return {
      status: 'blocked',
      answer: 'I could not verify this request from the available Avenize data, so I will not present an unsupported conclusion.',
      claims: [],
      evidence: materialEvidence,
      limitations: limitations.length ? limitations : ['The specialist returned no verified evidence.'],
      verification,
    }
  }

  const lowConfidence = materialEvidence.filter(item => item.confidence === 'low').length
  const hasUncertainty = materialEvidence.some(item => Boolean(item.uncertainty))
  const status = lowConfidence > 0 || hasUncertainty ? 'partially_verified' : 'verified'
  const evidenceSummary = materialEvidence.map(item => `${item.metric}: ${typeof item.value === 'object' ? JSON.stringify(item.value) : String(item.value)}`).join('; ')
  const answer = `${claims.join(' ')} Evidence: ${evidenceSummary}${hasUncertainty ? ' Some evidence has stated limitations.' : '.'}`

  return { status, answer, claims, evidence: materialEvidence, limitations, verification }
}
