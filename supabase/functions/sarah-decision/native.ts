export type DecisionKind = 'ALLOW' | 'REVIEW' | 'BLOCK' | 'RECOMMEND'

export type NativeDecisionInput = {
  question: string
  request_kind?: string
  deterministic_risk?: string
}

export type NativeDecision = {
  source: 'avenize-native'
  decision: DecisionKind
  confidence: number
  requires_human: boolean
  reason: string
  evidence: string[]
  policy_version: string
}

const HIGH_IMPACT_TERMS = ['delete','remove','refund','payout','payment','transfer','withdraw','terminate','fire','disable','close account','change role','permission','password','security','export data','bulk','mass']
const REVIEW_TERMS = ['approve','approval','expense','invoice','discount','credit','contract','legal','hire','salary','payroll','customer complaint','overdue','collection','escalate','publish']
const isHighRisk = (risk?: string) => ['high','critical','severe'].includes(String(risk || '').toLowerCase())
const includesAny = (value: string, terms: string[]) => terms.some(term => value.includes(term))

export function evaluateNativeDecision(input: NativeDecisionInput): NativeDecision {
  const question = input.question.trim().toLowerCase()
  const risk = String(input.deterministic_risk || 'low').toLowerCase()
  const kind = String(input.request_kind || 'general').toLowerCase()
  const evidence: string[] = [`request_kind:${kind}`, `deterministic_risk:${risk}`]

  if (isHighRisk(risk)) return { source:'avenize-native', decision:'BLOCK', confidence:0.99, requires_human:true, reason:'The application risk policy requires a human-controlled path for high-impact requests.', evidence:[...evidence,'high-risk-policy'], policy_version:'native-decision-v1' }
  if (includesAny(question, HIGH_IMPACT_TERMS)) return { source:'avenize-native', decision:'REVIEW', confidence:0.96, requires_human:true, reason:'The request appears to affect money, access, security, records, or an irreversible business action.', evidence:[...evidence,'high-impact-action'], policy_version:'native-decision-v1' }
  if (includesAny(question, REVIEW_TERMS)) return { source:'avenize-native', decision:'REVIEW', confidence:0.91, requires_human:true, reason:'The request appears consequential and should be checked against the organisation approval policy before execution.', evidence:[...evidence,'consequential-business-action'], policy_version:'native-decision-v1' }
  if (kind === 'recommendation' || kind === 'planning' || kind === 'analysis') return { source:'avenize-native', decision:'RECOMMEND', confidence:0.88, requires_human:false, reason:'The request is advisory and does not by itself require an irreversible action.', evidence:[...evidence,'advisory-request'], policy_version:'native-decision-v1' }
  return { source:'avenize-native', decision:'ALLOW', confidence:0.84, requires_human:false, reason:'No high-impact or consequential action was detected; continue through normal application policy checks.', evidence:[...evidence,'low-impact-request'], policy_version:'native-decision-v1' }
}