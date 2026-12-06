import {
  assessRelationship,
  type HumanBusinessEvent,
  type RelationshipAssessment,
  type RelationshipThresholds,
} from './humanBusinessLayer'

export interface RelationshipCarePreferences {
  /** Authoritative communication preference from the existing contact record. */
  communicationOptOut: boolean
  /** Authoritative unresolved count from the existing support/complaint source. */
  unresolvedComplaintCount: number
  /** Optional authoritative relationship end timestamp. */
  endedAt?: string | null
}

export interface RelationshipCareReview {
  businessId: string
  personId: string
  assessment: RelationshipAssessment
  internalOnly: true
  evidenceEventIds: string[]
  lastMeaningfulInteractionAt: string | null
}

const meaningfulKinds = new Set<HumanBusinessEvent['kind']>([
  'customer_acquired',
  'customer_returned',
  'customer_feedback',
  'complaint_resolved',
  'project_delivered',
  'milestone_reached',
  'partnership_started',
])

/**
 * Build private care-review suggestions from existing canonical evidence and
 * authoritative contact/support preferences. This is not a customer score,
 * does not send messages, and never treats missing data as inactivity.
 */
export function buildRelationshipCareReviews(
  events: HumanBusinessEvent[],
  businessId: string,
  preferencesByPerson: Record<string, RelationshipCarePreferences>,
  asOf: string,
  thresholds?: RelationshipThresholds,
): RelationshipCareReview[] {
  if (!businessId.trim()) throw new Error('A business identity is required.')
  if (!Number.isFinite(Date.parse(asOf))) throw new Error('A valid assessment date is required.')

  const people = new Set(
    events
      .filter((event) => event.businessId === businessId && Boolean(event.personId?.trim()))
      .map((event) => event.personId as string),
  )

  return [...people].sort().map((personId) => {
    const evidence = events
      .filter((event) => event.businessId === businessId
        && event.personId === personId
        && event.verified
        && Boolean(event.sourceRef.trim())
        && Number.isFinite(Date.parse(event.occurredAt))
        && meaningfulKinds.has(event.kind))
      .sort((a, b) => Date.parse(b.occurredAt) - Date.parse(a.occurredAt)
        || a.id.localeCompare(b.id))

    const preferences = preferencesByPerson[personId]
    const validPreferences = Boolean(preferences)
      && typeof preferences?.communicationOptOut === 'boolean'
      && Number.isSafeInteger(preferences?.unresolvedComplaintCount)
      && (preferences?.unresolvedComplaintCount ?? -1) >= 0
      && (!preferences?.endedAt || Number.isFinite(Date.parse(preferences.endedAt)))
    const assessment = assessRelationship({
      lastMeaningfulInteractionAt: evidence[0]?.occurredAt ?? null,
      unresolvedComplaintCount: validPreferences ? preferences!.unresolvedComplaintCount : 0,
      endedAt: validPreferences ? preferences!.endedAt ?? null : null,
      // Missing or malformed preference data must not be interpreted as permission to contact.
      communicationOptOut: !validPreferences || preferences!.communicationOptOut,
    }, asOf, thresholds)

    return {
      businessId,
      personId,
      assessment,
      internalOnly: true,
      evidenceEventIds: evidence.map((event) => event.id),
      lastMeaningfulInteractionAt: evidence[0]?.occurredAt ?? null,
    }
  })
}
