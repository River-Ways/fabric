export type SarahActionRisk = 'low' | 'medium' | 'high' | 'critical'

export type SarahActionIntent = {
  actionType: 'create_task' | 'send_notification' | 'update_deal'
  target: string
  /** Which Avenize record the action will change, in user language. */
  affectedObject: string
  requestedChange: string
  risk: SarahActionRisk
  requiresApproval: boolean
  missingFields: string[]
  rationale: string
  /** What the user should expect to happen, stated plainly before confirming. */
  consequence: string
  /** Who or what is affected beyond the record itself. */
  affects: string
}

/**
 * Consequential verbs. These change money, access, commitments or other
 * people's work, so they must never execute silently.
 */
const APPROVAL_WORDS =
  /\b(delete|deleting|remove|removing|archive|cancel|cancelling|canceling|refund|refunding|pay|paying|transfer|transferring|approve|approving|reject|rejecting|change permission|permissions?|disable|disabling|deactivate|revoke|terminate|close deal|move deal|update deal|send externally|email externally|publish|sign|commit)\b/i

/** Verbs that spend or move money specifically — a higher grade of risk. */
const FINANCIAL_WORDS = /\b(pay|paying|payment|refund|refunding|transfer|transferring|invoice|invoicing|charge|salary|payroll|purchase|purchasing|withdraw)\b/i

/** Verbs where the loss is not recoverable by an ordinary edit. */
const IRREVERSIBLE_WORDS = /\b(delete|deleting|remove permanently|purge|destroy|terminate|revoke|archive permanently)\b/i

/** Acts that reach people outside the business. */
const EXTERNAL_WORDS = /\b(external|client|customer|public|customer-facing|outside the business|send to the client)\b/i

const TASK_TARGET = 'task'
const NOTIFICATION_TARGET = 'in-app notification recipient'
const DEAL_TARGET = 'deal'

const TARGET_TO_OBJECT: Record<string, string> = {
  [TASK_TARGET]: 'Tasks',
  [NOTIFICATION_TARGET]: 'Notifications',
  [DEAL_TARGET]: 'Deals',
}

/**
 * Build an explicit, auditable statement of what a proposed action does.
 *
 * `question` is the user's own request, so the wording stays faithful to what
 * they asked for rather than reinterpreting it.
 */
function describe(
  question: string,
  affectedObject: string,
  opts: { financial: boolean; irreversible: boolean; external: boolean },
): { consequence: string; affects: string } {
  const request = question.trim().replace(/\s+/g, ' ')
  const consequence = request
    ? `Sarah will change one record in ${affectedObject}: ${request}`
    : `Sarah will change one record in ${affectedObject}`

  let affects = 'Only this record changes; nothing else in the business is touched.'
  if (opts.financial) affects = 'This affects money, so an authorized approver must review it first.'
  else if (opts.irreversible) affects = 'This cannot be undone by an ordinary edit, so an authorized approver must review it first.'
  else if (opts.external) affects = 'This is visible outside the business, so an authorized approver must review it first.'

  return { consequence, affects }
}

export function inferSarahActionIntent(
  question: string,
  actionType: SarahActionIntent['actionType'],
): SarahActionIntent {
  const q = question.trim()
  const explicitConsequential = APPROVAL_WORDS.test(q)
  const financial = FINANCIAL_WORDS.test(q)
  const irreversible = IRREVERSIBLE_WORDS.test(q)
  const external = EXTERNAL_WORDS.test(q)

  const baseTarget =
    actionType === 'create_task'
      ? TASK_TARGET
      : actionType === 'send_notification'
        ? NOTIFICATION_TARGET
        : DEAL_TARGET
  const affectedObject = TARGET_TO_OBJECT[baseTarget]

  // Deal mutations are material business-state mutations and always require
  // review. Any request that moves money, is irreversible, or reaches outside
  // the business requires review too — those are exactly the actions a user
  // must not be able to trigger by accident.
  const requiresApproval =
    actionType === 'update_deal' ? true : explicitConsequential || financial || irreversible || external

  const risk: SarahActionRisk = irreversible
    ? 'critical'
    : financial || external
      ? 'high'
      : requiresApproval
        ? 'medium'
        : 'low'

  const rationale = irreversible
    ? 'This irreversibly changes a record, so it cannot proceed without authorized approval.'
    : financial
      ? 'This moves or commits money, so it cannot proceed without authorized approval.'
      : external
        ? 'This reaches people outside the business, so it cannot proceed without authorized approval.'
        : actionType === 'update_deal'
          ? 'Changing a deal is a material business-state mutation and requires an authorized approver.'
          : explicitConsequential
            ? 'The request contains a consequential change verb.'
            : 'This is reversible, stays inside the business, and involves no money.'

  const { consequence, affects } = describe(q, affectedObject, { financial, irreversible, external })

  return {
    actionType,
    target: baseTarget,
    affectedObject,
    requestedChange: q,
    risk,
    requiresApproval,
    missingFields: [],
    rationale,
    consequence,
    affects,
  }
}
