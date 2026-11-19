import { supabase } from './supabase'

/** Analytics is telemetry. It must never block auth/onboarding. */
export function recordAnalyticsEventSafe(input: {
  businessId?: string | null
  userId?: string | null
  eventName: string
  category?: string | null
  page?: string | null
  component?: string | null
  action?: string | null
  metadata?: Record<string, unknown>
  durationMs?: number | null
  sessionId?: string | null
}) {
  // Resolve identity from the authenticated Supabase session. Never trust a
  // caller-supplied user ID, and do not send incomplete pre-membership events.
  void (async () => {
    if (!input.businessId) return

    const { data: { user }, error } = await supabase.auth.getUser()
    if (error || !user) return
    if (input.userId && input.userId !== user.id) return

    await supabase.rpc('record_analytics_event', {
      p_business_id: input.businessId,
      p_user_id: user.id,
      p_event_name: input.eventName,
      p_category: input.category ?? null,
      p_page: input.page ?? null,
      p_component: input.component ?? null,
      p_action: input.action ?? null,
      p_metadata: input.metadata ?? {},
      p_duration_ms: input.durationMs ?? null,
      p_session_id: input.sessionId ?? null,
    })
  })().catch(() => {
    // Telemetry must never block the primary user action.
  })
}
