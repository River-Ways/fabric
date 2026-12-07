import { describe, expect, it } from 'vitest'
import { buildRelationshipCareReviews } from '../../../src/lib/humanRelationshipCare'
import type { HumanBusinessEvent } from '../../../src/lib/humanBusinessLayer'

const event = (overrides: Partial<HumanBusinessEvent> = {}): HumanBusinessEvent => ({
  id: 'event-1',
  businessId: 'business-1',
  personId: 'person-1',
  kind: 'customer_returned',
  occurredAt: '2026-10-01T10:00:00.000Z',
  sourceRef: 'crm:activity-1',
  verified: true,
  visibility: 'internal',
  ...overrides,
})

describe('buildRelationshipCareReviews', () => {
  it('uses only verified, meaningful events from the selected business and person', () => {
    const reviews = buildRelationshipCareReviews([
      event(),
      event({ id: 'payment', kind: 'payment', occurredAt: '2026-12-05T10:00:00.000Z' }),
      event({ id: 'unverified', verified: false, sourceRef: '', occurredAt: '2026-12-05T10:00:00.000Z' }),
      event({ id: 'other-business', businessId: 'business-2', occurredAt: '2026-12-05T10:00:00.000Z' }),
    ], 'business-1', { 'person-1': { communicationOptOut: false, unresolvedComplaintCount: 0 } }, '2026-11-15T10:00:00.000Z')
    expect(reviews).toHaveLength(1)
    expect(reviews[0].evidenceEventIds).toEqual(['event-1'])
    expect(reviews[0].assessment.state).toBe('at-risk')
    expect(reviews[0].assessment.inactiveDays).toBe(45)
    expect(reviews[0].internalOnly).toBe(true)
  })

  it('prioritizes unresolved complaints for human care review', () => {
    const [review] = buildRelationshipCareReviews([event()], 'business-1', {
      'person-1': { communicationOptOut: false, unresolvedComplaintCount: 1 },
    }, '2026-12-06T10:00:00.000Z')
    expect(review.assessment.state).toBe('needs-care')
    expect(review.assessment.reasons.join(' ')).toContain('unresolved customer concern')
  })

  it('never recommends contact when preferences are missing or opted out', () => {
    const [missing] = buildRelationshipCareReviews([event()], 'business-1', {}, '2026-12-06T10:00:00.000Z')
    const [optedOut] = buildRelationshipCareReviews([event()], 'business-1', {
      'person-1': { communicationOptOut: true, unresolvedComplaintCount: 0 },
    }, '2026-12-06T10:00:00.000Z')
    expect(missing.assessment.state).toBe('do-not-contact')
    expect(optedOut.assessment.state).toBe('do-not-contact')
  })

  it('fails closed when communication or complaint preferences are malformed', () => {
    const [review] = buildRelationshipCareReviews([event()], 'business-1', {
      'person-1': { communicationOptOut: false, unresolvedComplaintCount: -1 },
    }, '2026-12-06T10:00:00.000Z')
    expect(review.assessment.state).toBe('do-not-contact')
  })

  it('keeps missing verified interaction as unknown, not inactive', () => {
    const [review] = buildRelationshipCareReviews([
      event({ verified: false, sourceRef: '' }),
    ], 'business-1', { 'person-1': { communicationOptOut: false, unresolvedComplaintCount: 0 } }, '2026-12-06T10:00:00.000Z')
    expect(review.assessment.state).toBe('unknown')
    expect(review.lastMeaningfulInteractionAt).toBeNull()
    expect(review.evidenceEventIds).toEqual([])
  })

  it('does not create a review from another business', () => {
    expect(buildRelationshipCareReviews([
      event({ businessId: 'business-2' }),
    ], 'business-1', {}, '2026-12-06T10:00:00.000Z')).toEqual([])
  })

  it('requires a business identity and valid assessment date', () => {
    expect(() => buildRelationshipCareReviews([], '', {}, '2026-12-06T10:00:00.000Z')).toThrow()
    expect(() => buildRelationshipCareReviews([], 'business-1', {}, 'invalid')).toThrow()
  })
})
