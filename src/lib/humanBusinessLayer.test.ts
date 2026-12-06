import { describe, expect, it } from 'vitest'
import {
  adaptCanonicalBusinessEvents,
  assessRelationship,
  buildWrappedSummary,
  calculateBusinessStreak,
  compareWrappedSummaries,
  evaluateRecognition,
  getPeriodWindow,
  type HumanBusinessEvent,
} from './humanBusinessLayer'

const window = {
  period: 'weekly' as const,
  startAt: '2026-12-01T00:00:00.000Z',
  endAt: '2026-12-08T00:00:00.000Z',
  timezone: 'Africa/Lagos',
}

const events: HumanBusinessEvent[] = [
  { id: 'e1', businessId: 'b1', kind: 'sale', occurredAt: '2026-12-02T10:00:00.000Z', sourceRef: 'invoice:1', verified: true, visibility: 'customer_shareable', personId: 'c1', amountMinor: 125000, currency: 'NGN' },
  { id: 'e2', businessId: 'b1', kind: 'sale', occurredAt: '2026-12-03T10:00:00.000Z', sourceRef: 'invoice:2', verified: false, visibility: 'public_shareable', personId: 'c2', amountMinor: 50000, currency: 'NGN' },
  { id: 'e3', businessId: 'b2', kind: 'sale', occurredAt: '2026-12-04T10:00:00.000Z', sourceRef: 'invoice:3', verified: true, visibility: 'public_shareable', personId: 'c3', amountMinor: 90000, currency: 'NGN' },
  { id: 'e4', businessId: 'b1', kind: 'payment', occurredAt: '2026-12-08T00:00:00.000Z', sourceRef: 'payment:4', verified: true, visibility: 'internal', amountMinor: 20000, currency: 'NGN' },
]

describe('Avenize Human Business Layer', () => {
  it('builds period summaries from verified events for one business only', () => {
    const summary = buildWrappedSummary(events, window, 'b1')
    expect(summary.verifiedEventCount).toBe(1)
    expect(summary.unverifiedEventCount).toBe(1)
    expect(summary.peopleCount).toBe(1)
    expect(summary.financialTotalsMinorByKind).toEqual({ sale: { NGN: 125000 } })
    expect(summary.shareableEventIds).toEqual(['e1'])
    expect(summary.sourceCoverage).toBe('verified-events-present')
  })

  it('keeps sale and payment amounts separate to prevent double-counting revenue and cash collection', () => {
    const withPayment = [...events, { id: 'e5', businessId: 'b1', kind: 'payment' as const, occurredAt: '2026-12-04T10:00:00.000Z', sourceRef: 'payment:5', verified: true, visibility: 'internal' as const, amountMinor: 125000, currency: 'NGN' }]
    const summary = buildWrappedSummary(withPayment, window, 'b1')
    expect(summary.financialTotalsMinorByKind).toEqual({ sale: { NGN: 125000 }, payment: { NGN: 125000 } })
  })

  it('uses a half-open period window so boundary events are not double-counted', () => {
    expect(buildWrappedSummary(events, window, 'b1').totalsByKind).toEqual({ sale: 1 })
  })

  it('does not claim a report has data when there are no verified events', () => {
    const summary = buildWrappedSummary(events, window, 'missing-business')
    expect(summary.verifiedEventCount).toBe(0)
    expect(summary.sourceCoverage).toBe('no-verified-events')
  })

  it('prioritises opt-out and ended relationship boundaries', () => {
    expect(assessRelationship({ communicationOptOut: true, unresolvedComplaintCount: 0 }, '2026-12-06T00:00:00Z').state).toBe('do-not-contact')
    expect(assessRelationship({ communicationOptOut: false, unresolvedComplaintCount: 0, endedAt: '2026-12-01T00:00:00Z' }, '2026-12-06T00:00:00Z').state).toBe('ended')
  })

  it('treats unresolved complaints as needs-care before inactivity labels', () => {
    const result = assessRelationship({
      communicationOptOut: false,
      unresolvedComplaintCount: 1,
      lastMeaningfulInteractionAt: '2026-09-01T00:00:00Z',
    }, '2026-12-06T00:00:00Z')
    expect(result.state).toBe('needs-care')
    expect(result.internalOnly).toBe(true)
  })

  it('classifies twilight only as an internal signal after the configured threshold', () => {
    const result = assessRelationship({
      communicationOptOut: false,
      unresolvedComplaintCount: 0,
      lastMeaningfulInteractionAt: '2026-10-01T00:00:00Z',
    }, '2026-12-06T00:00:00Z')
    expect(result.state).toBe('twilight')
    expect(result.internalOnly).toBe(true)
  })

  it('does not break a streak on non-operating days and stops at missing observations', () => {
    const result = calculateBusinessStreak([
      { date: '2026-12-01', isOperatingDay: true, observed: true, targetMet: true },
      { date: '2026-12-02', isOperatingDay: true, observed: true, targetMet: true },
      { date: '2026-12-03', isOperatingDay: false, observed: true, targetMet: false },
      { date: '2026-12-04', isOperatingDay: true, observed: true, targetMet: true },
      { date: '2026-12-05', isOperatingDay: true, observed: false, targetMet: false },
    ], '2026-12-05', ['2026-12-01', '2026-12-02', '2026-12-04', '2026-12-05'])
    expect(result.current).toBe(0)
    expect(result.longest).toBe(3)
    expect(result.longestStartDate).toBe('2026-12-01')
    expect(result.longestEndDate).toBe('2026-12-04')
    expect(result.incompleteDates).toEqual(['2026-12-05'])
  })

  it('requires attributable evidence and consent before public recognition', () => {
    const base = {
      id: 'r1',
      businessId: 'b1',
      personId: 'c1',
      kind: 'star-client' as const,
      periodStart: '2026-12-01T00:00:00Z',
      periodEnd: '2027-01-01T00:00:00Z',
      evidenceRefs: ['invoice:1', 'feedback:2'],
      criteriaSummary: 'Verified repeat engagement and positive customer feedback',
      verified: true,
      personConsent: false,
      shareLevel: 'public' as const,
    }
    expect(evaluateRecognition(base).eligible).toBe(false)
    expect(evaluateRecognition({ ...base, personConsent: true }).eligible).toBe(true)
    expect(evaluateRecognition({ ...base, evidenceRefs: [] }).eligible).toBe(false)
  })

  it('keeps Promise Keeper evidence-based and flags overdue commitments for human review', async () => {
    const { assessCommitment } = await import('./humanBusinessLayer')
    const base = {
      id: 'promise-1',
      businessId: 'b1',
      ownerId: 'staff-1',
      title: 'Deliver the approved project update',
      dueAt: '2026-12-04T12:00:00Z',
      lifecycle: 'open' as const,
      sourceRef: 'task:123',
      verified: true,
    }
    expect(assessCommitment(base, '2026-12-06T12:00:00Z', 'Africa/Lagos').state).toBe('overdue')
    expect(assessCommitment(base, '2026-12-06T12:00:00Z', 'Africa/Lagos').requiresAttention).toBe(true)
    expect(assessCommitment({ ...base, verified: false }, '2026-12-06T12:00:00Z', 'Africa/Lagos').state).toBe('unknown')
  })

  it('builds Avenize Moments from verified, source-backed events for the requested business', async () => {
    const { buildAvenizeMoments } = await import('./humanBusinessLayer')
    const moments = buildAvenizeMoments(events, 'b1')
    expect(moments.map((moment) => moment.id)).toEqual(['e1'])
    expect(moments[0].sourceRef).toBe('invoice:1')
  })


  it('builds weekly boundaries in the business timezone across daylight-saving changes', () => {
    const result = getPeriodWindow('2026-03-15T16:00:00.000Z', 'weekly', 'America/New_York')
    expect(result.startAt).toBe('2026-03-09T04:00:00.000Z')
    expect(result.endAt).toBe('2026-03-16T04:00:00.000Z')
    expect(result.timezone).toBe('America/New_York')
  })

  it('builds monthly, quarterly and yearly windows from the business-local date', () => {
    expect(getPeriodWindow('2026-12-06T12:00:00.000Z', 'monthly', 'Africa/Lagos').startAt)
      .toBe('2026-11-30T23:00:00.000Z')
    expect(getPeriodWindow('2026-12-06T12:00:00.000Z', 'quarterly', 'Africa/Lagos').startAt)
      .toBe('2026-09-30T23:00:00.000Z')
    expect(getPeriodWindow('2026-12-06T12:00:00.000Z', 'yearly', 'Africa/Lagos').endAt)
      .toBe('2026-12-31T23:00:00.000Z')
  })

  it('rejects invalid business timezones and week-start settings', () => {
    expect(() => getPeriodWindow('2026-12-06T12:00:00Z', 'weekly', 'Not/A_Timezone')).toThrow()
    expect(() => getPeriodWindow('2026-12-06T12:00:00Z', 'weekly', 'Africa/Lagos', 7)).toThrow()
  })


  it('adapts canonical business_events rows without inventing verification or shareability', () => {
    const adapted = adaptCanonicalBusinessEvents([
      { id: 'evt-1', business_id: 'biz-a', event_type: 'DealWon', occurred_at: '2026-12-06T10:00:00Z', entity_id: 'deal-1', payload: { value: '125000' } },
      { id: 'evt-2', business_id: 'biz-a', event_type: 'PaymentReceived', occurred_at: '2026-12-06T11:00:00Z', payload: { verified: true, source_ref: 'payment:2', amount_minor: '25000', currency: 'ngn', person_id: 'person-1' } },
      { id: 'evt-3', business_id: 'biz-a', event_type: 'UnknownEvent', occurred_at: '2026-12-06T12:00:00Z' },
      { id: 'evt-4', business_id: 'biz-a', event_type: 'DealWon', occurred_at: 'invalid' },
    ])
    expect(adapted).toHaveLength(2)
    expect(adapted[0]).toMatchObject({ kind: 'sale', verified: false, sourceRef: '', visibility: 'internal' })
    expect(adapted[1]).toMatchObject({ kind: 'payment', verified: true, sourceRef: 'payment:2', amountMinor: 25000, currency: 'NGN', personId: 'person-1' })
    expect(buildWrappedSummary(adapted, window, 'biz-a').verifiedEventCount).toBe(1)
  })


  it('compares adjacent Wrapped periods without mixing currencies or inventing percentage baselines', () => {
    const previousWindow = { ...window, startAt: '2026-11-24T00:00:00.000Z', endAt: '2026-12-01T00:00:00.000Z' }
    const currentWindow = { ...window, startAt: '2026-12-01T00:00:00.000Z', endAt: '2026-12-08T00:00:00.000Z' }
    const previous = buildWrappedSummary([
      { ...events[0], id: 'prior-sale', occurredAt: '2026-11-28T10:00:00.000Z', amountMinor: 100000 },
    ], previousWindow, 'b1')
    const current = buildWrappedSummary([
      { ...events[0], id: 'current-sale', occurredAt: '2026-12-02T10:00:00.000Z', amountMinor: 150000 },
      { ...events[0], id: 'current-usd', occurredAt: '2026-12-03T10:00:00.000Z', amountMinor: 500, currency: 'USD' },
    ], currentWindow, 'b1')
    const comparison = compareWrappedSummaries(current, previous)
    expect(comparison.comparablePeriod).toBe(true)
    expect(comparison.verifiedEventCount).toMatchObject({ current: 2, previous: 1, change: 1, changePercent: 100 })
    expect(comparison.financialTotalsMinorByKind.sale?.NGN).toMatchObject({ current: 150000, previous: 100000, change: 50000, changePercent: 50 })
    expect(comparison.financialTotalsMinorByKind.sale?.USD).toMatchObject({ current: 500, previous: 0, change: 500, changePercent: null })
  })

  it('rejects comparisons across gaps, overlaps, or unequal period lengths', () => {
    const current = buildWrappedSummary(events, window, 'b1')
    const nonAdjacentWindow = { ...window, startAt: '2026-11-23T00:00:00.000Z', endAt: '2026-11-30T00:00:00.000Z' }
    const previous = buildWrappedSummary(events, nonAdjacentWindow, 'b1')
    expect(() => compareWrappedSummaries(current, previous)).toThrow()
  })

  it('compares adjacent calendar months even when month lengths differ', () => {
    const previousWindow = { period: 'monthly' as const, startAt: '2026-01-01T00:00:00.000Z', endAt: '2026-02-01T00:00:00.000Z', timezone: 'Africa/Lagos' }
    const currentWindow = { period: 'monthly' as const, startAt: '2026-02-01T00:00:00.000Z', endAt: '2026-03-01T00:00:00.000Z', timezone: 'Africa/Lagos' }
    const previous = buildWrappedSummary([], previousWindow, 'b1')
    const current = buildWrappedSummary([], currentWindow, 'b1')
    expect(compareWrappedSummaries(current, previous).comparablePeriod).toBe(true)
  })

})
