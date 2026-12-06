import { supabase } from './supabase'
import {
  adaptCanonicalBusinessEvents,
  type CanonicalBusinessEventRow,
  type HumanBusinessEvent,
  type PeriodWindow,
} from './humanBusinessLayer'

const MAX_PERIOD_EVENTS = 1000

export interface HumanBusinessEventReadResult {
  status: 'loaded' | 'unavailable'
  events: HumanBusinessEvent[]
  truncated: boolean
  error?: string
}

/**
 * Read the existing canonical business event ledger for one authorized tenant.
 * RLS remains authoritative; the explicit business_id predicate is defense in
 * depth and makes accidental cross-tenant aggregation impossible in callers.
 * A failed read is unavailable, never an empty/zero-activity result.
 */
export async function loadHumanBusinessEvents(
  businessId: string,
  window: PeriodWindow,
): Promise<HumanBusinessEventReadResult> {
  if (!businessId.trim()) {
    return { status: 'unavailable', events: [], truncated: false, error: 'A business context is required.' }
  }
  const start = Date.parse(window.startAt)
  const end = Date.parse(window.endAt)
  if (!Number.isFinite(start) || !Number.isFinite(end) || start >= end || !window.timezone.trim()) {
    return { status: 'unavailable', events: [], truncated: false, error: 'The requested business period is invalid.' }
  }

  const { data, error } = await supabase
    .from('business_events')
    .select('id,business_id,event_type,occurred_at,entity_id,payload,source,processed,processing_error,confidence')
    .eq('business_id', businessId)
    .gte('occurred_at', window.startAt)
    .lt('occurred_at', window.endAt)
    .order('occurred_at', { ascending: true })
    .order('id', { ascending: true })
    .limit(MAX_PERIOD_EVENTS + 1)

  if (error || !data) {
    return {
      status: 'unavailable',
      events: [],
      truncated: false,
      error: 'Business activity could not be loaded. No metrics have been inferred.',
    }
  }

  const rows = data.slice(0, MAX_PERIOD_EVENTS) as unknown as CanonicalBusinessEventRow[]
  return {
    status: 'loaded',
    events: adaptCanonicalBusinessEvents(rows),
    truncated: data.length > MAX_PERIOD_EVENTS,
  }
}
