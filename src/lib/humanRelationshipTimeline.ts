import type { HumanBusinessEvent } from './humanBusinessLayer'

export interface RelationshipTimelineItem {
  eventId: string
  occurredAt: string
  kind: HumanBusinessEvent['kind']
  verification: 'verified' | 'needs-verification'
  sourceRef: string | null
  visibility: 'internal' | 'customer_shareable' | 'public_shareable'
}

export interface RelationshipTimeline {
  businessId: string
  personId: string
  internalOnly: true
  items: RelationshipTimelineItem[]
  verifiedCount: number
  needsVerificationCount: number
  lastVerifiedInteractionAt: string | null
}

/**
 * Build a private, tenant-scoped relationship history from canonical events.
 * Unverified records remain visible as unverified but never advance the
 * last-verified-interaction marker or become customer-facing relationship claims.
 */
export function buildRelationshipTimeline(
  events: HumanBusinessEvent[],
  businessId: string,
  personId: string,
): RelationshipTimeline {
  if (!businessId.trim() || !personId.trim()) {
    throw new Error('A business and person identity are required.')
  }

  const scoped = events
    .filter((event) => event.businessId === businessId && event.personId === personId)
    .filter((event) => Number.isFinite(Date.parse(event.occurredAt)))
    .sort((a, b) => Date.parse(a.occurredAt) - Date.parse(b.occurredAt)
      || a.id.localeCompare(b.id))

  const items = scoped.map((event): RelationshipTimelineItem => {
    const verified = event.verified && Boolean(event.sourceRef.trim())
    return {
      eventId: event.id,
      occurredAt: event.occurredAt,
      kind: event.kind,
      verification: verified ? 'verified' : 'needs-verification',
      sourceRef: verified ? event.sourceRef : null,
      visibility: event.visibility,
    }
  })

  const verifiedItems = items.filter((item) => item.verification === 'verified')
  return {
    businessId,
    personId,
    internalOnly: true,
    items,
    verifiedCount: verifiedItems.length,
    needsVerificationCount: items.length - verifiedItems.length,
    lastVerifiedInteractionAt: verifiedItems.at(-1)?.occurredAt ?? null,
  }
}
