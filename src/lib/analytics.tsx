/**
 * Analytics Events Tracking
 * Lightweight event log for funnel tracking and bug discovery.
 *
 * Analytics is strictly non-blocking. It must never participate in auth,
 * membership, onboarding, routing, or access decisions.
 */

import { useEffect, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'

export interface AnalyticsEvent {
  business_id?: string
  staff_id?: string
  event_name: string
  meta?: Record<string, unknown>
}

let pendingEvents: AnalyticsEvent[] = []
let flushTimeout: ReturnType<typeof setTimeout> | null = null
const FLUSH_INTERVAL = 1000
const MAX_BATCH_SIZE = 10

async function getAuthenticatedUserId(): Promise<string | null> {
  try {
    const { data } = await supabase.auth.getSession()
    return data.session?.user?.id ?? null
  } catch {
    return null
  }
}

export interface AnalyticsRpcPayloadInput {
  businessId: string
  userId: string
  eventName: string
  category?: string | null
  page?: string | null
  component?: string | null
  action?: string | null
  metadata?: Record<string, unknown> | null
  durationMs?: number | null
  sessionId?: string | null
}

/**
 * The ten-argument `record_analytics_event` overload is the only one granted to
 * `authenticated`. The five-argument overload is service_role-only, so calling
 * it as a user fails with "permission denied for function". Always send the
 * full argument set: the parameter names disambiguate the overload, and unused
 * optional arguments are passed as explicit nulls.
 */
export function buildAnalyticsRpcPayload(input: AnalyticsRpcPayloadInput) {
  return {
    p_business_id: input.businessId,
    p_user_id: input.userId,
    p_event_name: input.eventName,
    p_category: input.category ?? null,
    p_page: input.page ?? null,
    p_component: input.component ?? null,
    p_action: input.action ?? null,
    p_metadata: input.metadata ?? {},
    p_duration_ms: input.durationMs ?? null,
    p_session_id: input.sessionId ?? null,
  }
}

let analyticsFailureWarned = false

/**
 * Telemetry stays best-effort, but a rejection must not be invisible: a
 * silently swallowed failure is how the five-argument call went unnoticed.
 */
function reportAnalyticsFailure(error: unknown): void {
  if (analyticsFailureWarned) return
  analyticsFailureWarned = true
  console.warn('[analytics] event rejected by the analytics RPC; further occurrences suppressed', error)
}

/** Track an event. Never throws into product flows. */
export async function trackEvent(
  eventName: string,
  meta?: Record<string, unknown>,
  options?: {
    businessId?: string
    staffId?: string
    immediate?: boolean
  },
): Promise<void> {
  const event: AnalyticsEvent = {
    event_name: eventName,
    meta: meta || {},
    business_id: options?.businessId,
    staff_id: options?.staffId,
  }

  if (options?.immediate) {
    await flushEvent(event)
    return
  }

  pendingEvents.push(event)
  if (pendingEvents.length >= MAX_BATCH_SIZE) {
    await flushPending()
    return
  }
  if (!flushTimeout) flushTimeout = setTimeout(flushPending, FLUSH_INTERVAL)
}

/**
 * Send telemetry only when there is a real authenticated business context.
 * In particular, Auth-only users currently in onboarding have no staff row
 * yet; sending analytics with null p_user_id/business_id used to generate
 * production 400s and noisy auth diagnostics.
 */
async function flushEvent(event: AnalyticsEvent): Promise<void> {
  if (!event.business_id) return
  const userId = await getAuthenticatedUserId()
  if (!userId) return

  try {
    const { error } = await supabase.rpc(
      'record_analytics_event',
      buildAnalyticsRpcPayload({
        businessId: event.business_id,
        userId,
        eventName: event.event_name,
        category: 'user_action',
        metadata: event.meta,
      }),
    )
    if (error) reportAnalyticsFailure(error)
  } catch (error) {
    // Telemetry is best-effort: never surface or retry into product flows, but
    // do not hide the rejection either.
    reportAnalyticsFailure(error)
  }
}

async function flushPending(): Promise<void> {
  if (flushTimeout) {
    clearTimeout(flushTimeout)
    flushTimeout = null
  }
  if (pendingEvents.length === 0) return

  const events = pendingEvents
  pendingEvents = []

  const userId = await getAuthenticatedUserId()
  if (!userId) return

  // Events without a business context are deliberately dropped. They are
  // usually pre-membership/onboarding events and cannot satisfy the secure
  // analytics RPC's business ownership check.
  const validEvents = events.filter((event) => !!event.business_id)
  if (!validEvents.length) return

  try {
    const results = await Promise.all(
      validEvents.map((event) =>
        supabase.rpc(
          'record_analytics_event',
          buildAnalyticsRpcPayload({
            businessId: event.business_id as string,
            userId,
            eventName: event.event_name,
            category: 'user_action',
            metadata: event.meta,
          }),
        ),
      ),
    )
    const failed = results.find((result) => result.error)
    if (failed?.error) reportAnalyticsFailure(failed.error)
  } catch (error) {
    // Analytics must not become an infinite retry loop or affect onboarding.
    reportAnalyticsFailure(error)
  }
}

export const ANALYTICS_EVENTS = {
  ONBOARDING_STARTED: 'onboarding_started',
  ONBOARDING_STEP_COMPLETED: 'onboarding_step_completed',
  ONBOARDING_STEP_FAILED: 'onboarding_step_failed',
  ONBOARDING_RPC_FAILED: 'onboarding_rpc_failed',
  ONBOARDING_COMPLETED: 'onboarding_completed',
  FEATURE_ENABLED: 'feature_enabled',
  FEATURE_DISABLED: 'feature_disabled',
  FEATURE_ERROR: 'feature_error',
  SETTINGS_2FA_ENABLED: 'settings_2fa_enabled',
  SETTINGS_2FA_DISABLED: 'settings_2fa_disabled',
  SETTINGS_SSO_VIEWED: 'settings_sso_viewed',
  SETTINGS_SIGN_OUT_ALL_DEVICES: 'settings_sign_out_all_devices',
  NAVIGATION_ERROR: 'navigation_error',
  PAGE_LOAD_ERROR: 'page_load_error',
  AUTOMATION_CREATED: 'automation_created',
  AUTOMATION_ENABLED: 'automation_enabled',
  AUTOMATION_DISABLED: 'automation_deleted',
  AUTOMATION_RUN_FAILED: 'automation_run_failed',
  WEBHOOK_CREATED: 'webhook_created',
  WEBHOOK_DELETED: 'webhook_deleted',
  WEBHOOK_TEST_FAILED: 'webhook_test_failed',
  DEAL_CREATED: 'deal_created',
  DEAL_WON: 'deal_won',
  DEAL_LOST: 'deal_lost',
  CONTACT_CREATED: 'contact_created',
  RPC_FAILED: 'rpc_failed',
  CONSOLE_ERROR: 'console_error',
} as const

export type AnalyticsEventName = (typeof ANALYTICS_EVENTS)[keyof typeof ANALYTICS_EVENTS]

export function useAnalytics() {
  const { staff } = useAuth()
  const staffRef = useRef(staff)
  staffRef.current = staff

  return {
    track: (eventName: string, meta?: Record<string, unknown>) => {
      void trackEvent(eventName, meta, {
        businessId: staffRef.current?.business_id,
        staffId: staffRef.current?.id,
      })
    },
    trackImmediate: (eventName: string, meta?: Record<string, unknown>) => {
      void trackEvent(eventName, meta, {
        businessId: staffRef.current?.business_id,
        staffId: staffRef.current?.id,
        immediate: true,
      })
    },
  }
}

export function withPageTracking<P extends object>(
  WrappedComponent: React.ComponentType<P>,
  pageName: string,
): React.FC<P> {
  const displayName = WrappedComponent.displayName || WrappedComponent.name || 'Component'

  const WithPageTracking: React.FC<P> = (props) => {
    const { staff } = useAuth()

    useEffect(() => {
      void trackEvent('page_view', {
        page: pageName,
        path: window.location.pathname,
      }, {
        businessId: staff?.business_id,
        staffId: staff?.id,
      })

      return () => {
        void flushPending()
      }
    }, [staff])

    return <WrappedComponent {...props} />
  }

  WithPageTracking.displayName = `WithPageTracking(${displayName})`
  return WithPageTracking
}

export function flushAnalytics(): void {
  void flushPending()
}
