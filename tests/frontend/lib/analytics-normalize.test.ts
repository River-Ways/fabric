import { describe, expect, it } from 'vitest'
import { aggregateUserActivity, normalizeStoredAnalyticsEvent } from '../../../src/lib/analytics-normalize'

describe('analytics event schema compatibility', () => {
  it('normalizes canonical event_type/event_data rows written by the database RPC', () => {
    const event = normalizeStoredAnalyticsEvent({
      id: 'event-1',
      user_id: 'user-1',
      business_id: 'business-1',
      event_type: 'page_view:/app/crm',
      event_data: {
        category: 'page_view',
        page: '/app/crm',
        action: 'view',
        metadata: { source: 'navigation' },
        duration_ms: 24,
        session_id: 'session-1',
      },
      created_at: '2026-10-14T10:00:00.000Z',
    })

    expect(event.event_name).toBe('page_view:/app/crm')
    expect(event.category).toBe('page_view')
    expect(event.page).toBe('/app/crm')
    expect(event.action).toBe('view')
    expect(event.metadata).toEqual({ source: 'navigation' })
    expect(event.duration_ms).toBe(24)
    expect(event.session_id).toBe('session-1')
  })

  it('keeps legacy top-level values when present', () => {
    const event = normalizeStoredAnalyticsEvent({
      event_type: 'legacy-event',
      event_data: { category: 'search', action: 'old-action' },
      event_name: 'preferred-name',
      category: 'feature_usage',
      action: 'preferred-action',
      metadata: { legacy: true },
    })
    expect(event.event_name).toBe('preferred-name')
    expect(event.category).toBe('feature_usage')
    expect(event.action).toBe('preferred-action')
    expect(event.metadata).toEqual({ legacy: true })
  })

  it('aggregates activity only from the supplied tenant-scoped event rows', () => {
    const events = [
      normalizeStoredAnalyticsEvent({ user_id: 'user-1', event_type: 'a', created_at: '2026-10-13T10:00:00Z' }),
      normalizeStoredAnalyticsEvent({ user_id: 'user-1', event_type: 'b', created_at: '2026-10-14T10:00:00Z' }),
      normalizeStoredAnalyticsEvent({ user_id: 'user-2', event_type: 'c', created_at: '2026-10-12T10:00:00Z' }),
      normalizeStoredAnalyticsEvent({ event_type: 'anonymous', created_at: '2026-10-14T11:00:00Z' }),
    ]
    expect(aggregateUserActivity(events)).toEqual([
      { user_id: 'user-1', event_count: 2, last_activity_at: '2026-10-14T10:00:00Z' },
      { user_id: 'user-2', event_count: 1, last_activity_at: '2026-10-12T10:00:00Z' },
    ])
  })
})
