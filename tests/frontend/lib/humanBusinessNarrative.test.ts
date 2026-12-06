import { describe, expect, it } from 'vitest'
import { buildWrappedStory } from '../../../src/lib/humanBusinessNarrative'
import type { HumanBusinessEvent, WrappedSummary } from '../../../src/lib/humanBusinessLayer'

const summary = (overrides: Partial<WrappedSummary> = {}): WrappedSummary => ({
  period: 'weekly',
  startAt: '2026-12-01T00:00:00.000Z',
  endAt: '2026-12-08T00:00:00.000Z',
  timezone: 'Africa/Lagos',
  verifiedEventCount: 2,
  unverifiedEventCount: 1,
  peopleCount: 1,
  totalsByKind: { sale: 1, project_delivered: 1 },
  financialTotalsMinorByKind: {},
  sourceCoverage: 'verified-events-present',
  shareableEventIds: ['e1'],
  ...overrides,
})

const events: HumanBusinessEvent[] = [
  { id: 'e1', businessId: 'b1', kind: 'sale', occurredAt: '2026-12-02T10:00:00.000Z', sourceRef: 'invoice:1', verified: true, visibility: 'customer_shareable', personId: 'p1' },
  { id: 'e2', businessId: 'b1', kind: 'project_delivered', occurredAt: '2026-12-03T10:00:00.000Z', sourceRef: 'project:1', verified: true, visibility: 'internal' },
  { id: 'e3', businessId: 'b1', kind: 'payment', occurredAt: '2026-12-04T10:00:00.000Z', sourceRef: 'payment:1', verified: false, visibility: 'public_shareable' },
  { id: 'outside', businessId: 'b1', kind: 'sale', occurredAt: '2026-12-08T00:00:00.000Z', sourceRef: 'invoice:2', verified: true, visibility: 'public_shareable' },
]

describe('buildWrappedStory', () => {
  it('creates a source-backed story and limits shareable IDs to verified in-window events', () => {
    const story = buildWrappedStory(summary(), events, 'b1')
    expect(story.confidence).toBe('verified-activity')
    expect(story.shareableEventIds).toEqual(['e1'])
    expect(story.cards.map((card) => card.kind)).toEqual(['opening', 'people', 'moment', 'coverage', 'closing'])
    expect(story.cards.find((card) => card.kind === 'moment')?.evidenceEventIds).toEqual(['e2'])
  })

  it('uses an honest insufficient-evidence state instead of manufacturing a recap', () => {
    const story = buildWrappedStory(summary({ verifiedEventCount: 0, unverifiedEventCount: 3, peopleCount: 0, shareableEventIds: [], sourceCoverage: 'no-verified-events' }), events.map((event) => ({ ...event, verified: false })), 'b1')
    expect(story.confidence).toBe('insufficient-verified-activity')
    expect(story.cards[0].title).toBe('Your story is still taking shape')
    expect(story.shareableEventIds).toEqual([])
  })

  it('does not let summary share IDs expose events outside the verified source window', () => {
    const story = buildWrappedStory(summary({ shareableEventIds: ['e1', 'outside', 'e3'] }), events, 'b1')
    expect(story.shareableEventIds).toEqual(['e1'])
  })
})


describe('buildWrappedStory tenant isolation', () => {
  it('excludes events from every other business', () => {
    const story = buildWrappedStory(summary(), [...events, { ...events[0], id: 'other', businessId: 'b2' }], 'b1')
    expect(story.cards[0].metric).toBe('2')
    expect(story.shareableEventIds).toEqual(['e1'])
  })

  it('does not reuse a source event identifier from a different business', () => {
    const story = buildWrappedStory(summary({ shareableEventIds: ['foreign'] }), [{ ...events[0], id: 'foreign', businessId: 'b2' }, ...events], 'b1')
    expect(story.shareableEventIds).toEqual([])
    expect(story.cards[0].metric).toBe('2')
  })

  it('rejects missing tenant identity and invalid period windows', () => {
    expect(() => buildWrappedStory(summary(), events, '')).toThrow()
    expect(() => buildWrappedStory(summary({ endAt: '2026-11-30T00:00:00.000Z' }), events, 'b1')).toThrow()
  })
})
