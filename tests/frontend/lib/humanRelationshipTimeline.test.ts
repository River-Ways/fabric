import { describe, expect, it } from 'vitest'
import { buildRelationshipTimeline } from '../../../src/lib/humanRelationshipTimeline'
import type { HumanBusinessEvent } from '../../../src/lib/humanBusinessLayer'

const event = (overrides: Partial<HumanBusinessEvent> = {}): HumanBusinessEvent => ({
  id: 'event-1',
  businessId: 'business-1',
  personId: 'person-1',
  kind: 'customer_returned',
  occurredAt: '2026-12-05T10:00:00.000Z',
  sourceRef: 'invoice:1',
  verified: true,
  visibility: 'internal',
  ...overrides,
})

describe('buildRelationshipTimeline', () => {
  it('isolates the requested business and person', () => {
    const timeline = buildRelationshipTimeline([
      event(),
      event({ id: 'other-business', businessId: 'business-2' }),
      event({ id: 'other-person', personId: 'person-2' }),
    ], 'business-1', 'person-1')
    expect(timeline.items.map((item) => item.eventId)).toEqual(['event-1'])
    expect(timeline.internalOnly).toBe(true)
  })

  it('keeps unverified records visible without treating them as verified history', () => {
    const timeline = buildRelationshipTimeline([
      event({ id: 'verified', occurredAt: '2026-12-04T10:00:00.000Z' }),
      event({ id: 'unverified', verified: false, sourceRef: '', occurredAt: '2026-12-05T10:00:00.000Z' }),
    ], 'business-1', 'person-1')
    expect(timeline.verifiedCount).toBe(1)
    expect(timeline.needsVerificationCount).toBe(1)
    expect(timeline.items[1].sourceRef).toBeNull()
    expect(timeline.lastVerifiedInteractionAt).toBe('2026-12-04T10:00:00.000Z')
  })

  it('sorts chronologically and deterministically', () => {
    const timeline = buildRelationshipTimeline([
      event({ id: 'later', occurredAt: '2026-12-06T10:00:00.000Z' }),
      event({ id: 'earlier', occurredAt: '2026-12-04T10:00:00.000Z' }),
    ], 'business-1', 'person-1')
    expect(timeline.items.map((item) => item.eventId)).toEqual(['earlier', 'later'])
  })

  it('does not infer a last interaction from invalid or unverified timestamps', () => {
    const timeline = buildRelationshipTimeline([
      event({ id: 'bad-date', occurredAt: 'not-a-date' }),
      event({ id: 'unverified', verified: false, sourceRef: '' }),
    ], 'business-1', 'person-1')
    expect(timeline.lastVerifiedInteractionAt).toBeNull()
  })

  it('requires explicit tenant and person identity', () => {
    expect(() => buildRelationshipTimeline([], '', 'person-1')).toThrow()
    expect(() => buildRelationshipTimeline([], 'business-1', '')).toThrow()
  })
})
