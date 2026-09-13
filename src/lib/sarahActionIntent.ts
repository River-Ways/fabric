export type SarahActionRisk = 'low' | 'medium' | 'high' | 'critical'

export type SarahActionIntent = {
  actionType: 'create_task' | 'send_notification' | 'update_deal'
  target: string
  requestedChange: string
  risk: SarahActionRisk
  requiresApproval: boolean
  missingFields: string[]
  rationale: string
}

const APPROVAL_WORDS = /\b(delete|remove|cancel|refund|pay|transfer|approve|reject|change permission|disable|send externally|close deal|move deal|update deal)\b/i

export function inferSarahActionIntent(question: string, actionType: SarahActionIntent['actionType']): SarahActionIntent {
  const q = question.trim()
  const explicitConsequential = APPROVAL_WORDS.test(q)

  if (actionType === 'create_task') {
    return {
      actionType,
      target: 'task',
      requestedChange: q,
      risk: explicitConsequential ? 'medium' : 'low',
      requiresApproval: explicitConsequential,
      missingFields: [],
      rationale: explicitConsequential ? 'The request contains a consequential change verb.' : 'Creating an ordinary task is reversible and non-financial.',
    }
  }

  if (actionType === 'send_notification') {
    return {
      actionType,
      target: 'in-app notification recipient',
      requestedChange: q,
      risk: explicitConsequential ? 'medium' : 'low',
      requiresApproval: explicitConsequential,
      missingFields: [],
      rationale: explicitConsequential ? 'The notification request includes a consequential instruction.' : 'An in-app notification is non-financial and reversible at the business-data level.',
    }
  }

  return {
    actionType,
    target: 'deal',
    requestedChange: q,
    risk: 'medium',
    requiresApproval: true,
    missingFields: [],
    rationale: 'Changing a deal is a material business-state mutation and requires an authorized approver.',
  }
}
