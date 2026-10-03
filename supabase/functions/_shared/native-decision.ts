export type NativeChoiceDecision = {
  enabled: false
  provider: 'avenize-native'
  choice: 'autonomous' | 'review' | 'block' | 'recommend'
  confidence: number
  probabilities: Record<string, number>
  reason: string
}

type NativeInput = {
  question: string
  mode?: string
  specialist?: string
  deterministic_risk?: string
  is_state_changing_action?: boolean
}

const highImpact = ['refund','payment','approve','delete','permission','close','transfer','payout','withdraw','terminate','fire','password','security','export data','bulk','mass']
const reviewTerms = ['expense','invoice','discount','credit','contract','legal','hire','salary','payroll','customer complaint','overdue','collection','escalate','publish']

const hasAny=(v:string,terms:string[])=>terms.some(t=>v.includes(t))
const probs=(choice:'autonomous'|'review'|'block'|'recommend',confidence:number)=>({
  autonomous: choice==='autonomous'?confidence:0.03,
  review: choice==='review'?confidence:0.03,
  block: choice==='block'?confidence:0.01,
  recommend: choice==='recommend'?confidence:0.03,
})

export function evaluateNativeChoice(input: NativeInput): NativeChoiceDecision {
  const q=input.question.trim().toLowerCase()
  const risk=String(input.deterministic_risk||'low').toLowerCase()
  const action=Boolean(input.is_state_changing_action)
  if(['critical','severe'].includes(risk)) return {enabled:false,provider:'avenize-native',choice:'block',confidence:0.99,probabilities:probs('block',0.99),reason:'Critical or severe risk requires a blocked automatic path.'}
  if(risk==='high' || (action && hasAny(q,highImpact))) return {enabled:false,provider:'avenize-native',choice:'review',confidence:0.98,probabilities:probs('review',0.98),reason:'A consequential or high-impact action requires human review.'}
  if(action && hasAny(q,reviewTerms)) return {enabled:false,provider:'avenize-native',choice:'review',confidence:0.93,probabilities:probs('review',0.93),reason:'The action appears consequential and should be checked against business approval policy.'}
  if(['answer','investigate','planning','analysis'].includes(String(input.mode||'')) && !action) return {enabled:false,provider:'avenize-native',choice:'recommend',confidence:0.88,probabilities:probs('recommend',0.88),reason:'This is an advisory path and does not itself require an irreversible action.'}
  return {enabled:false,provider:'avenize-native',choice:'autonomous',confidence:0.84,probabilities:probs('autonomous',0.84),reason:'No high-impact condition was detected; continue only within existing Avenize permissions and policy.'}
}
