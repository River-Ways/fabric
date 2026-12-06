import { describe, expect, it } from 'vitest'
import { adaptCanonicalBusinessEvents, type CanonicalBusinessEventRow } from '../../../src/lib/humanBusinessLayer'

const row = (overrides: Partial<CanonicalBusinessEventRow> = {}): CanonicalBusinessEventRow => ({
  id: 'event-1',
  business_id: 'business-1',
  event_type: 'DealWon',
  occurred_at: '2026-12-05T10:00:00.000Z',
  entity_id: 'deal-1',
  payload: {},
  source: 'system',
  processed: true,
  processing_error: null,
  confidence: null,
  ...overrides,
})

describe('adaptCanonicalBusinessEvents evidence contract', () => {
  it('uses successfully processed trusted ledger events as attributable evidence', () => {
    const [event] = adaptCanonicalBusinessEvents([row()])
    expect(event.verified).toBe(true)
    expect(event.sourceRef).toBe('business_events:event-1')
  })

  it('does not promote unprocessed or failed ledger events to verified evidence', () => {
    const events = adaptCanonicalBusinessEvents([
      row({ processed: false }),
      row({ processing_error: 'handler failed' }),
    ])
    expect(events.every((event) => !event.verified && event.sourceRef === '')).toBe(true)
  })

  it('does not treat AI-gateway events as verified without explicit source evidence', () => {
    const [event] = adaptCanonicalBusinessEvents([row({ source: 'ai_gateway', confidence: 0.99 })])
    expect(event.verified).toBe(false)
    expect(event.sourceRef).toBe('')
  })

  it('accepts explicit verified source references even when the event was not processed', () => {
    const [event] = adaptCanonicalBusinessEvents([
      row({ processed: false, payload: { verified: true, source_ref: 'invoice:verified-1' } }),
    ])
    expect(event.verified).toBe(true)
    expect(event.sourceRef).toBe('invoice:verified-1')
  })

  it('does not trust a payload source_ref unless its verified flag is explicit', () => {
    const [event] = adaptCanonicalBusinessEvents([row({ payload: { source_ref: 'unverified:payload' } })])
    expect(event.verified).toBe(true)
    expect(event.sourceRef).toBe('business_events:event-1')
  })

  it('ignores unsupported event kinds rather than inventing a category', () => {
    expect(adaptCanonicalBusinessEvents([row({ event_type: 'UnknownEvent' })])).toEqual([])
  })
})
