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
import { useActiveBusinessId } from './BusinessContext'
import { isSchemaAvailable, markSchemaUnavailable, isPermanentSchemaError } from './schemaAvailability'
import { trackWorkspaceActivated, trackRetainedUsage } from './ga4'

const Table = 'usage_events' as const
// Date-only activation marker (no business/user identifier) so retained usage
// can be measured as "returned on a later day than activation".
const ACTIVATION_DAY_KEY = 'avenize_activation_day'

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
const retainedTracked = new Set<string>()

function readActivationDay(): string | null {
  try {
    return localStorage.getItem(ACTIVATION_DAY_KEY)
  } catch {
    return null
  }
}

function writeActivationDay(day: string): void {
  try {
    localStorage.setItem(ACTIVATION_DAY_KEY, day)
  } catch {
    /* storage unavailable — retained-usage measurement is best-effort */
  }
}

function dayIndexBetween(from: string, to: string): number | null {
  const a = Date.parse(from)
  const b = Date.parse(to)
  if (Number.isNaN(a) || Number.isNaN(b)) return null
  return Math.floor((b - a) / 86_400_000)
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
  const businessId = useActiveBusinessId(staff)
  const location = useLocation()

  useEffect(() => {
    if (!businessId || !staff?.user_id) return
    let cancelled = false

    ;(async () => {
      const { data: membership, error } = await supabase.from('staff').select('id')
        .eq('user_id', staff.user_id)
        .eq('business_id', businessId)
        .eq('is_active', true)
        .maybeSingle()
      if (cancelled || error || !membership) return

      // Match the longest prefix that maps to a module (e.g. /app/crm/123 → crm)
      const path = location.pathname
      const match = Object.keys(ROUTE_MODULE)
        .filter(prefix => path.startsWith(prefix))
        .sort((a, b) => b.length - a.length)[0]
      const moduleKey = match ? ROUTE_MODULE[match] : null
      if (!moduleKey) return

      if (!activationTracked.has(businessId)) {
        activationTracked.add(businessId)
        trackWorkspaceActivated(moduleKey)
        if (!readActivationDay()) writeActivationDay(new Date().toISOString())
      } else if (!retainedTracked.has(businessId)) {
        const activationDay = readActivationDay()
        const dayIndex = activationDay ? dayIndexBetween(activationDay, new Date().toISOString()) : null
        if (dayIndex != null && dayIndex >= 1) {
          retainedTracked.add(businessId)
          trackRetainedUsage({ module: moduleKey, dayIndex })
        }
      }

      if (!sessionId) sessionId = crypto.randomUUID()
      if (!isSchemaAvailable(Table)) return

      // Fire-and-forget; never await, never throw on failure.
      supabase.from('usage_events').insert({
        business_id: businessId,
        staff_id: membership.id,
        module_key: moduleKey,
        route: path,
        action: 'view',
        session_id: sessionId,
      }).then((res: any) => {
        if (res?.error && isPermanentSchemaError(res.error)) markSchemaUnavailable(Table)
      }, () => { /* swallow — telemetry must never break UX */ })
    })()

    return () => { cancelled = true }

  }, [businessId, staff?.user_id, location.pathname])
}
