/**
 * Lightweight usage telemetry — logs which module/route a business opens.
 *
 * Purpose: tell the BUILDER empirically which of the 61 L2 modules deserve
 * the next sprint and which are dead weight. Independent of entitlements —
 * this is instrumentation, not a feature.
 *
 * Fire-and-forget: failures never block UX and are swallowed. The write is
 * open to authenticated via RLS (a business logs its own events).
 */
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from './schemaAvailability'
import { trackWorkspaceActivated, trackRetainedUsage } from './ga4'

const Table = 'usage_events' as const

// Route prefix → module key. Keep aligned with ROUTE_MODULE in Shell.tsx.
const ROUTE_MODULE: Record<string, string> = {
  '/app/crm': 'crm',
  '/app/leads': 'crm',
  '/app/finance': 'finance',
  '/app/payments': 'finance',
  '/app/payroll': 'finance',
  '/app/tasks': 'tasks',
  '/app/tickets': 'tasks',
  '/app/people': 'hr',
  '/app/projects': 'projects',
  '/app/inventory': 'inventory',
  '/app/knowledge': 'knowledge',
  '/app/approvals': 'approvals',
  '/app/calendar': 'calendar',
  '/app/legal': 'legal',
  '/app/procurement': 'procurement',
  '/app/intelligence': 'intelligence',
  '/app/market': 'market',
  '/app/memory': 'memory',
  '/app/reality-gap': 'reality_gap',
  '/app/self-audit': 'self_audit',
  '/app/cockpit': 'cockpit',
  '/app/wall': 'wall',
  '/app/reports': 'reports',
  '/app/automations': 'automations',
  '/app/settings': 'settings',
}

let sessionId: string | null = null
const activationTracked = new Set<string>()

/** Modules already counted as retained usage in this session. */
const retentionTracked = new Set<string>()

const ACTIVATED_KEY = 'avenize_activated_businesses'

/**
 * Whether this browser activated the business in an *earlier* session.
 *
 * `activationTracked` is in-memory, so it resets on every reload and cannot
 * distinguish a first visit from a return visit. Persisting the activation
 * lets retention mean what it says.
 */
function wasActivatedInPriorSession(businessId: string): boolean {
  if (typeof window === 'undefined') return false
  try {
    const raw = window.localStorage.getItem(ACTIVATED_KEY)
    if (!raw) return false
    const ids = JSON.parse(raw)
    return Array.isArray(ids) && ids.includes(businessId)
  } catch {
    return false
  }
}

function markActivated(businessId: string): void {
  if (typeof window === 'undefined') return
  try {
    const raw = window.localStorage.getItem(ACTIVATED_KEY)
    const parsed = raw ? JSON.parse(raw) : null
    const ids: string[] = Array.isArray(parsed) ? parsed : []
    if (!ids.includes(businessId)) {
      ids.push(businessId)
      window.localStorage.setItem(ACTIVATED_KEY, JSON.stringify(ids.slice(-10)))
    }
  } catch {
    /* storage unavailable — retention tracking is best-effort */
  }
}

/**
 * Emit a structured usage event (#14 self-instrumentation). Use for the
 * richer PRD metrics: onboarding step/completion, workflow start/complete,
 * tool select/deselect, feature activation. The route-change 'view' hook
 * below handles passive views; this is for explicit milestones.
 *
 * Fire-and-forget: never await, never throw on failure. Telemetry must not
 * break UX or block the action that triggered it.
 */
export function logUsageEvent(params: {
  businessId: string
  staffId?: string
  moduleKey: string
  action: string
  context?: Record<string, any>
}) {
  if (!sessionId) sessionId = crypto.randomUUID()
  if (!isSchemaAvailable(Table)) return
  supabase.from('usage_events').insert({
    business_id: params.businessId,
    staff_id: params.staffId ?? null,
    module_key: params.moduleKey,
    action: params.action,
    context: params.context ?? {},
    session_id: sessionId,
  }).then((res: any) => {
    if (res?.error && isPermanentSchemaError(res.error)) markSchemaUnavailable(Table)
  }, () => { /* swallow — telemetry must never break UX */ })
}

export function useUsageTracking() {
  const { staff } = useAuth()
  const location = useLocation()

  useEffect(() => {
    if (!staff?.business_id) return
    // Match the longest prefix that maps to a module (e.g. /app/crm/123 → crm)
    const path = location.pathname
    const match = Object.keys(ROUTE_MODULE)
      .filter(prefix => path.startsWith(prefix))
      .sort((a, b) => b.length - a.length)[0]
    const moduleKey = match ? ROUTE_MODULE[match] : null
    if (!moduleKey) return

    if (!activationTracked.has(staff.business_id)) {
      activationTracked.add(staff.business_id)
      trackWorkspaceActivated(moduleKey)
    }

    // Retention: this browser has already activated this business in an
    // earlier session, so using a module now is return usage rather than
    // first activation. Persisted (not in-memory) so it survives reloads —
    // an in-memory flag cannot tell a first visit from a return visit.
    if (wasActivatedInPriorSession(staff.business_id) && !retentionTracked.has(moduleKey)) {
      retentionTracked.add(moduleKey)
      trackRetainedUsage({ module: moduleKey })
    }
    markActivated(staff.business_id)

    if (!sessionId) sessionId = crypto.randomUUID()
    if (!isSchemaAvailable(Table)) return

    // Fire-and-forget; never await, never throw on failure.
    supabase.from('usage_events').insert({
      business_id: staff.business_id,
      staff_id: staff.id,
      module_key: moduleKey,
      route: path,
      action: 'view',
      session_id: sessionId,
    }).then((res: any) => {
      if (res?.error && isPermanentSchemaError(res.error)) markSchemaUnavailable(Table)
    }, () => { /* swallow — telemetry must never break UX */ })
  }, [staff?.business_id, staff?.id, location.pathname])
}
