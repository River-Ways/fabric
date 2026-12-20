// Pure rules for the appraisal lifecycle.
//
// The server is the authority (SECURITY DEFINER RPCs + RLS). These helpers only
// decide what the screen OFFERS, and they are kept in a separate module so the
// matrix can be tested without a DOM or a database. When the two disagree, the
// server wins and the UI shows its error.

export type ReviewStatus =
  | 'pending'
  | 'self_review'
  | 'manager_review'
  | 'calibration'
  | 'completed'
  | 'cancelled'

export type AcknowledgementState =
  | 'pending'
  | 'acknowledged'
  | 'acknowledged_with_reservations'
  | 'declined'

export type LifecycleAction =
  | 'submit_self'
  | 'submit_manager'
  | 'sign_off'
  | 'acknowledge'
  | 'correct'

export interface ReviewSubject {
  id: string
  staff_id: string
  reviewer_id?: string | null
  status?: string | null
  acknowledgement_state?: string | null
}

export interface Actor {
  staffId?: string | null
  role?: string | null
}

export const REVIEW_STATUSES: ReviewStatus[] = [
  'pending',
  'self_review',
  'manager_review',
  'calibration',
  'completed',
  'cancelled',
]

export const ACKNOWLEDGEMENT_STATES: Exclude<AcknowledgementState, 'pending'>[] = [
  'acknowledged',
  'acknowledged_with_reservations',
  'declined',
]

// Mirrors the whitelist in correct_performance_review. Sending a field outside
// it is refused by the server, so the client must not offer one.
export const CORRECTABLE_FIELDS = [
  'rating_overall',
  'rating_quality',
  'rating_productivity',
  'rating_communication',
  'rating_teamwork',
  'strengths',
  'areas_for_improvement',
  'improvements',
  'goals',
  'goals_achieved',
  'goals_next_period',
  'development_plan',
] as const

const MANAGER_ROLES = ['owner', 'admin', 'manager']
const CORRECTION_ROLES = ['owner', 'admin']

export function normaliseStatus(status?: string | null): ReviewStatus {
  return (REVIEW_STATUSES as string[]).includes(status ?? '')
    ? (status as ReviewStatus)
    : 'pending'
}

export function normaliseAcknowledgement(
  state?: string | null,
): AcknowledgementState {
  return state === 'acknowledged' ||
    state === 'acknowledged_with_reservations' ||
    state === 'declined'
    ? state
    : 'pending'
}

export function isManagerRole(role?: string | null): boolean {
  return MANAGER_ROLES.includes(role ?? '')
}

export function availableActions(
  review: ReviewSubject,
  actor: Actor,
): LifecycleAction[] {
  const status = normaliseStatus(review.status)
  const isSubject = !!actor.staffId && actor.staffId === review.staff_id
  const isReviewer = !!actor.staffId && actor.staffId === review.reviewer_id
  const manages = isManagerRole(actor.role)
  const actions: LifecycleAction[] = []

  if (isSubject && status === 'pending') {
    actions.push('submit_self')
  }
  if ((isReviewer || manages) && (status === 'pending' || status === 'self_review')) {
    actions.push('submit_manager')
  }
  if ((isReviewer || manages) && (status === 'manager_review' || status === 'calibration')) {
    actions.push('sign_off')
  }
  if (
    isSubject &&
    (status === 'manager_review' ||
      status === 'calibration' ||
      status === 'completed')
  ) {
    actions.push('acknowledge')
  }
  // Correcting a finalised review is owner/admin work, and never about
  // yourself: an owner who is the subject of a review cannot rewrite it.
  if (CORRECTION_ROLES.includes(actor.role ?? '') && !isSubject &&
      (status === 'completed' || status === 'cancelled')) {
    actions.push('correct')
  }

  return actions
}

export function statusLabel(status?: string | null): string {
  switch (normaliseStatus(status)) {
    case 'pending':
      return 'Not started'
    case 'self_review':
      return 'Self-assessment submitted'
    case 'manager_review':
      return 'With the manager'
    case 'calibration':
      return 'In calibration'
    case 'completed':
      return 'Signed off'
    case 'cancelled':
      return 'Cancelled'
  }
}

export function acknowledgementLabel(state?: string | null): string {
  switch (normaliseAcknowledgement(state)) {
    case 'pending':
      return 'Awaiting response'
    case 'acknowledged':
      return 'Acknowledged'
    case 'acknowledged_with_reservations':
      return 'Acknowledged with reservations'
    case 'declined':
      return 'Declined to acknowledge'
  }
}

function asComparable(value: unknown): string {
  if (value === null || value === undefined) return ''
  if (typeof value === 'number') return String(value)
  return String(value).trim()
}

/**
 * Only the fields that actually changed, restricted to the server's whitelist.
 * Sending the whole form would create a correction row claiming every field
 * changed, which is a false audit trail.
 */
export function correctionDiff(
  review: Record<string, unknown>,
  form: Record<string, unknown>,
): Record<string, unknown> {
  const changes: Record<string, unknown> = {}

  for (const field of CORRECTABLE_FIELDS) {
    if (!(field in form)) continue
    const before = review[field]
    const after = form[field]

    if (asComparable(before) === asComparable(after)) continue

    changes[field] =
      typeof after === 'string' && after.trim() === '' ? null : after
  }

  return changes
}

/** Acknowledgement is a response, never an agreement with the rating. */
export function acknowledgementRequiresReason(
  state: AcknowledgementState,
): boolean {
  return state === 'acknowledged_with_reservations' || state === 'declined'
}
