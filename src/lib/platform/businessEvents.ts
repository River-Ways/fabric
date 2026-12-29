import { supabase } from '../supabase'

export const BUSINESS_EVENTS = {
  CUSTOMER_CREATED: 'customer_created',
  REQUEST_CREATED: 'request_created',
  QUOTE_CREATED: 'quote_created',
  QUOTE_ACCEPTED: 'quote_accepted',
  ORDER_CREATED: 'order_created',
  PAYMENT_COMPLETED: 'payment_completed',
  REVENUE_RECOGNIZED: 'revenue_recognized',
  EMPLOYEE_CHECKED_IN: 'employee_checked_in',
  BREAK_STARTED: 'break_started',
  BREAK_ENDED: 'break_ended',
  EMPLOYEE_CHECKED_OUT: 'employee_checked_out',
  TASK_CREATED: 'task_created',
  TASK_COMPLETED: 'task_completed',
  MEETING_CREATED: 'meeting_created',
  MEETING_COMPLETED: 'meeting_completed',
  SARAH_ACTION_REQUESTED: 'sarah_action_requested',
  SARAH_ACTION_COMPLETED: 'sarah_action_completed',
  APPROVAL_STEP_APPROVED: 'approval_step_approved',
  APPROVAL_APPROVED: 'approval_approved',
  APPROVAL_REJECTED: 'approval_rejected',
} as const

export type BusinessEventType = (typeof BUSINESS_EVENTS)[keyof typeof BUSINESS_EVENTS]
export type BusinessEventSource = 'staff' | 'system' | 'automation' | 'ai_gateway' | 'integration'

export type BusinessEventInput = {
  businessId: string
  eventType: BusinessEventType | string
  entityType: string
  entityId?: string | null
  payload?: Record<string, unknown>
  relatedEntities?: unknown[]
  source?: BusinessEventSource
  actorId?: string | null
  captureMode?: string | null
  confidence?: number | null
}

/** One client gateway for the canonical `business_events` bus. */
export async function emitBusinessEvent(input: BusinessEventInput): Promise<string | null> {
  // record_business_capture rather than emit_business_event: the raw emitter is
  // revoked from authenticated because its SECURITY DEFINER body fans out to
  // handlers that write business records. The capture wrapper re-checks
  // membership and derives the actor and source server-side, so `source` and
  // `actorId` from the caller are not forwarded — the database owns them.
  const { data, error } = await supabase.rpc('record_business_capture', {
    p_business_id: input.businessId,
    p_event_type: input.eventType,
    p_entity_type: input.entityType,
    p_entity_id: input.entityId ?? null,
    p_payload: input.payload ?? {},
    p_related_entities: input.relatedEntities ?? [],
    p_capture_mode: input.captureMode ?? null,
    p_confidence: input.confidence ?? null,
  })
  if (error) {
    console.warn('Business event emission failed:', error)
    return null
  }
  return typeof data === 'string' ? data : null
}
