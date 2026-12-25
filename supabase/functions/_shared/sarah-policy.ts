import { evaluateNativeChoice } from './native-decision.ts'
import type { SarahRisk } from './sarah-orchestrator.ts'

export type SarahActionType = 'create_task' | 'send_notification' | 'update_deal'
const RISK_RANK: Record<SarahRisk, number> = { low: 0, medium: 1, high: 2, critical: 3 }

export function deriveSarahActionPolicy(input: {
  question: string
  actionType: SarahActionType
  nodeRisk: SarahRisk
  skillRisk: SarahRisk
  skillApprovalRequired: boolean
  specialist: string
}) {
  const risk = RISK_RANK[input.skillRisk] > RISK_RANK[input.nodeRisk] ? input.skillRisk : input.nodeRisk
  const decision = evaluateNativeChoice({
    question: input.question,
    mode: 'execute',
    specialist: input.specialist,
    deterministic_risk: risk,
    is_state_changing_action: true,
  })
  const blocked = decision.choice === 'block'
  const requiresApproval = !blocked && (
    risk === 'high' ||
    risk === 'critical' ||
    input.skillApprovalRequired ||
    input.actionType === 'update_deal' ||
    decision.choice === 'review'
  )
  return { risk, requiresApproval, blocked, decision }
}
