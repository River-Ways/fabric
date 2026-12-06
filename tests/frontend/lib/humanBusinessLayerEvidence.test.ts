import { describe, expect, it } from 'vitest'
import { adaptCanonicalBusinessEvents } from '../../../src/lib/humanBusinessLayer'

const row = (overrides: Record<string, unknown> = {}) => ({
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
    const [event] = adaptCanonicalBusinessEvents([row() as any])
    expect(event.verified).toBe(true)
    expect(event.sourceRef).toBe('business_events:event-1')
  })

  it('does not promote unprocessed or failed ledger events to verified evidence', () => {
    const events = adaptCanonicalBusinessEvents([
      row({ processed: false }) as any,
      row({ processing_error: 'handler failed' }) as any,
    ])
    expect(events.every((event) => !event.verified && event.sourceRef === '')).toBe(true)
  })

  it('does not treat AI-gateway events as verified without explicit source evidence', () => {
    const [event] = adaptCanonicalBusinessEvents([row({ source: 'ai_gateway', confidence: 0.99 }) as any])
    expect(event.verified).toBe(false)
    expect(event.sourceRef).toBe('')
  })

  it('accepts explicit verified source references even when the event was not processed', () => {
    const [event] = adaptCanonicalBusinessEvents([
      row({ processed: false, payload: { verified: true, source_ref: 'invoice:verified-1' } }) as any,
    ])
    expect(event.verified).toBe(true)
    expect(event.sourceRef).toBe('invoice:verified-1')
  })

  it('ignores unsupported event kinds rather than inventing a category', () => {
    expect(adaptCanonicalBusinessEvents([row({ event_type: 'UnknownEvent' }) as any])).toEqual([])
  })
})
