export interface StoredAnalyticsEvent {
  id?: string
  user_id?: string | null
  business_id?: string | null
  event_type?: string | null
  event_name?: string | null
  event_data?: Record<string, unknown> | null
  created_at?: string | null
  category?: string | null
  action?: string | null
  component?: string | null
  page?: string | null
  metadata?: Record<string, unknown> | null
  session_id?: string | null
}

export interface NormalizedAnalyticsEvent extends StoredAnalyticsEvent {
  event_name: string
  category: string
  action: string | null
  component: string | null
  page: string | null
  metadata: Record<string, unknown>
  duration_ms: number | null
  session_id: string | null
}

/** Normalize both legacy rows and the canonical event_type/event_data writer shape. */
export function normalizeStoredAnalyticsEvent(row: StoredAnalyticsEvent): NormalizedAnalyticsEvent {
  const payload = row.event_data && typeof row.event_data === 'object' && !Array.isArray(row.event_data)
    ? row.event_data
    : {}
  const metadata = row.metadata ?? (payload.metadata && typeof payload.metadata === 'object' && !Array.isArray(payload.metadata)
    ? payload.metadata as Record<string, unknown>
    : {})

  return {
    ...row,
    event_name: row.event_name || row.event_type || 'event',
    category: row.category || (typeof payload.category === 'string' ? payload.category : 'other'),
    action: row.action ?? (typeof payload.action === 'string' ? payload.action : null),
    component: row.component ?? (typeof payload.component === 'string' ? payload.component : null),
    page: row.page ?? (typeof payload.page === 'string' ? payload.page : null),
    metadata,
    duration_ms: typeof payload.duration_ms === 'number' ? payload.duration_ms : null,
    session_id: row.session_id ?? (typeof payload.session_id === 'string' ? payload.session_id : null),
  }
}

export function aggregateUserActivity(events: NormalizedAnalyticsEvent[]) {
  const activityByUser = new Map<string, { user_id: string; event_count: number; last_activity_at: string | null }>()
  for (const event of events) {
    if (!event.user_id) continue
    const existing = activityByUser.get(event.user_id)
    const timestamps = [existing?.last_activity_at, event.created_at || null]
      .filter((value): value is string => Boolean(value))
      .sort()
    const lastActivity = timestamps[timestamps.length - 1] ?? null
    activityByUser.set(event.user_id, {
      user_id: event.user_id,
      event_count: (existing?.event_count || 0) + 1,
      last_activity_at: lastActivity,
    })
  }
  return Array.from(activityByUser.values()).sort((a, b) =>
    (b.last_activity_at || '').localeCompare(a.last_activity_at || '')
  )
}
