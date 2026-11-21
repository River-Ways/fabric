/**
 * Tool Access Hook
 * Checks if current staff member has access to a specific tool/module
 * Combines: plan entitlements + functional role access
 */

import { useState, useEffect, useCallback, useRef } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'
import { useActiveBusinessId } from './BusinessContext'

// All available tools in the system. `description` is a short, plain-language
// summary of what the tool does — shown in onboarding + workspace settings so
// users understand what they're choosing (not just a label).
export const TOOLS = [
  { key: 'dashboard', label: 'Dashboard', category: 'core', description: 'Your workspace overview: what needs your attention right now.' },
  { key: 'crm', label: 'CRM', category: 'sales', description: 'Contacts, leads, and deals. Track your sales pipeline from first contact to close.' },
  { key: 'projects', label: 'Projects', category: 'ops', description: 'Plan and track project work with tasks, milestones, and progress.' },
  { key: 'finance', label: 'Finance', category: 'finance', description: 'Invoices, expenses, and revenue. The money side of your business.' },
  { key: 'quotes', label: 'Quotes', category: 'sales', description: 'Create and send price quotes to prospective customers.' },
  { key: 'payments', label: 'Payments', category: 'finance', description: 'Record payments and track what customers owe you.' },
  { key: 'accounting', label: 'Accounting', category: 'finance', description: 'Chart of accounts, journals, and financial reports.' },
  { key: 'people', label: 'People', category: 'hr', description: 'Your team: roles, profiles, and who does what.' },
  { key: 'inventory', label: 'Inventory', category: 'ops', description: 'Products, stock levels, and low-stock alerts.' },
  { key: 'reports', label: 'Reports', category: 'analytics', description: 'Build and run reports across your business data.' },
  { key: 'tasks', label: 'Tasks', category: 'ops', description: 'Your to-dos and deadlines. Assign work and track completion.' },
  { key: 'campaigns', label: 'Campaigns', category: 'marketing', description: 'Email marketing campaigns and their results.' },
  { key: 'social', label: 'Social Media', category: 'marketing', description: 'Schedule and manage social media posts.' },
  { key: 'automations', label: 'Automations', category: 'ops', description: 'Rules that run actions automatically when things happen.' },
  { key: 'tickets', label: 'Support', category: 'support', description: 'Customer support tickets and help requests.' },
  { key: 'chat', label: 'Chat', category: 'support', description: 'Internal team chat and conversations.' },
  { key: 'approvals', label: 'Approvals', category: 'hr', description: 'Requests that need a manager or owner to sign off.' },
  { key: 'requisitions', label: 'Requisitions', category: 'ops', description: 'Internal purchase requests before they become orders.' },
  { key: 'meetings', label: 'Meetings', category: 'ops', description: 'Schedule meetings and track outcomes.' },
  { key: 'knowledge', label: 'Knowledge', category: 'ops', description: 'A shared knowledge base of docs and how-tos.' },
  { key: 'calendar', label: 'Calendar', category: 'ops', description: 'Your schedule: events, deadlines, and appointments.' },
  { key: 'events', label: 'Events', category: 'ops', description: 'Company events and important dates.' },
  { key: 'time-tracking', label: 'Time Tracking', category: 'ops', description: 'Log hours worked on tasks and projects.' },
  { key: 'cashflow', label: 'Cash Flow', category: 'finance', description: 'Track money in and out, and forecast your cash position.' },
  { key: 'merit', label: 'Merit', category: 'hr', description: 'Recognize team members for good work.' },
  { key: 'social-recognition', label: 'Recognition', category: 'hr', description: 'Public recognition and kudos for your team.' },
  { key: 'api', label: 'API & Webhooks', category: 'settings', description: 'Programmatic access for developers.' },
  { key: 'branding', label: 'Branding', category: 'settings', description: 'Customize colors, logo, and appearance.' },
  { key: 'settings', label: 'Settings', category: 'settings', description: 'Account and workspace configuration.' },
] as const

export type ToolKey = typeof TOOLS[number]['key']

// Plan-based entitlements are sourced from the DATABASE (business_entitlements.features
// JSONB, the same source has_feature() and can_access_module() read), NOT from a
// hardcoded constant. Previously a hardcoded PLAN_ENTITLEMENTS defaulted every
// non-privileged user to the 'professional' tool set regardless of their actual
// plan — a parallel source of truth that could contradict the DB. The mapping
// below only translates feature-flag keys into the tool keys the nav uses; the
// entitlement decision itself is the DB's.
const FEATURE_TO_TOOLS: Record<string, ToolKey[]> = {
  crm: ['crm'], inventory: ['inventory'], projects: ['projects'],
  time_tracking: ['time-tracking'], invoicing: ['payments', 'accounting'],
  multi_currency: ['cashflow'], automations: ['automations'],
  campaigns: ['campaigns'], social_media: ['social'],
  support_tickets: ['tickets'], live_chat: ['chat'],
  knowledge_base: ['knowledge'], recognition: ['merit', 'social-recognition'],
  api_access: ['api'], custom_branding: ['branding'],
  advanced_analytics: ['reports'],
}

// Tools every plan (incl. free) gets — core chrome.
const BASE_TOOLS: ToolKey[] = ['dashboard', 'crm', 'people', 'tasks', 'settings', 'approvals', 'calendar', 'events', 'meetings']

// Derive the tool set a business is entitled to from its business_entitlements
// row (plan + features JSONB) — the single DB source of truth, the same one
// has_feature() and can_access_module() consult. Returns BASE_TOOLS plus every
// tool mapped from a feature flag that is true for this business.
function derivePlanTools(features: Record<string, boolean> | null | undefined): Set<ToolKey> {
  const set = new Set<ToolKey>(BASE_TOOLS)
  if (!features) return set
  for (const [feature, on] of Object.entries(features)) {
    if (on && feature in FEATURE_TO_TOOLS) {
      for (const t of FEATURE_TO_TOOLS[feature]) set.add(t)
    }
  }
  return set
}

// Staff role that bypasses functional role filtering (sees everything)
const PRIVILEGED_ROLES = ['owner', 'admin']

interface UseToolAccessResult {
  hasAccess: boolean
  loading: boolean
  error: string | null
}

// Helper type for Supabase nested query
type RoleToolAssignment = {
  functional_role_id: string
  functional_roles?: Array<{
    functional_role_tools?: Array<{ tool_key: string }>
  }>
}

export function useToolAccess(tool: ToolKey): UseToolAccessResult {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [hasAccess, setHasAccess] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const requestVersion = useRef(0)

  const checkAccess = useCallback(async () => {
    const version = ++requestVersion.current
    const isCurrent = () => requestVersion.current === version
    if (!staff?.user_id || !businessId) {
      if (isCurrent()) {
        setHasAccess(false)
        setError(null)
        setLoading(false)
      }
      return
    }

    setLoading(true)
    try {
      // Resolve the membership for the active subsidiary. The default staff
      // row is not necessarily the user's role or staff id in this business.
      const { data: membership, error: membershipError } = await supabase
        .from('staff')
        .select('id,role')
        .eq('user_id', staff.user_id)
        .eq('business_id', businessId)
        .eq('is_active', true)
        .maybeSingle()

      if (!isCurrent()) return
      if (membershipError || !membership) {
        setHasAccess(false)
        setError(membershipError?.message ?? 'Active business membership is unavailable')
        return
      }

      if (!isCurrent()) return
      if (PRIVILEGED_ROLES.includes(membership.role || '')) {
        setHasAccess(true)
        setError(null)
        return
      }

      const { data: ent, error: entitlementError } = await supabase
        .from('business_entitlements')
        .select('features')
        .eq('business_id', businessId)
        .maybeSingle()

      if (entitlementError) throw entitlementError
      if (!isCurrent()) return
      const planTools = derivePlanTools(ent?.features as any)
      if (!planTools.has(tool)) {
        setHasAccess(false)
        setError(null)
        return
      }

      const { data: roleData, error: roleError } = await supabase
        .from('staff_functional_roles')
        .select(`
          functional_role_id,
          functional_roles (
            functional_role_tools (tool_key)
          )
        `)
        .eq('staff_id', membership.id)

      if (!isCurrent()) return
      if (roleError) throw roleError

      const allowedTools = new Set<string>()
      for (const assignment of (roleData || []) as RoleToolAssignment[]) {
        const roles = assignment.functional_roles || []
        for (const role of roles) {
          for (const assigned of role.functional_role_tools || []) {
            allowedTools.add(assigned.tool_key)
          }
        }
      }

      setHasAccess(allowedTools.size === 0 ? true : allowedTools.has(tool))
      setError(null)
    } catch (err) {
      if (!isCurrent()) return
      console.error('Error checking tool access:', err)
      // Fail closed when the active subsidiary's entitlement or role source
      // cannot be resolved. Server-side module authorization remains final.
      setHasAccess(false)
      setError('Failed to check tool access')
    } finally {
      if (isCurrent()) setLoading(false)
    }
  }, [staff?.user_id, businessId, tool])

  useEffect(() => {
    void checkAccess()
    return () => { requestVersion.current += 1 }
  }, [checkAccess])

  return { hasAccess, loading, error }
}

// Hook to get all tools the current user can access for the active subsidiary.
export function useAccessibleTools(): { tools: ToolKey[]; loading: boolean } {
  const { staff } = useAuth()
  const businessId = useActiveBusinessId(staff)
  const [tools, setTools] = useState<ToolKey[]>([])
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    if (!staff?.user_id || !businessId) {
      setTools([])
      setLoading(false)
      return
    }

    let cancelled = false
    setLoading(true)
    setTools([])

    ;(async () => {
      try {
        const { data: membership, error: membershipError } = await supabase
          .from('staff')
          .select('id,role')
          .eq('user_id', staff.user_id)
          .eq('business_id', businessId)
          .eq('is_active', true)
          .maybeSingle()

        if (cancelled) return
        if (membershipError || !membership) {
          setTools([])
          return
        }

        if (PRIVILEGED_ROLES.includes(membership.role || '')) {
          setTools(TOOLS.map(t => t.key))
          return
        }

        const { data: ent, error: entitlementError } = await supabase
          .from('business_entitlements')
          .select('features')
          .eq('business_id', businessId)
          .maybeSingle()

        if (cancelled) return
        if (entitlementError) throw entitlementError
        const planTools = derivePlanTools(ent?.features as any)

        const { data, error } = await supabase
          .from('staff_functional_roles')
          .select(`
            functional_roles (
              functional_role_tools (tool_key)
            )
          `)
          .eq('staff_id', membership.id)

        if (cancelled) return
        if (error) {
          // Keep the business's plan tools as the compatibility fallback when
          // functional-role tables are not deployed in a legacy environment.
          setTools(Array.from(planTools))
          return
        }

        const allowedTools = new Set<ToolKey>(planTools)
        for (const assignment of (data || []) as RoleToolAssignment[]) {
          for (const role of assignment.functional_roles || []) {
            for (const assigned of role.functional_role_tools || []) {
              allowedTools.add(assigned.tool_key as ToolKey)
            }
          }
        }
        setTools(Array.from(allowedTools))
      } catch (err) {
        console.error('Error loading accessible tools:', err)
        if (!cancelled) setTools([])
      } finally {
        if (!cancelled) setLoading(false)
      }
    })()

    return () => { cancelled = true }
  }, [staff?.user_id, businessId])

  return { tools, loading }
}
