/**
 * Tool Access Hook
 * Checks if current staff member has access to a specific tool/module
 * Combines: plan entitlements + functional role access
 */

import { useState, useEffect } from 'react'
import { useBusiness } from './BusinessContext'
import { supabase } from './supabase'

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

// Owner/admin bypass functional-role filtering, but never business-plan entitlements.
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

async function resolveActiveMembership(businessId: string) {
  const { data, error } = await supabase.rpc('get_current_membership')
  if (error) throw error
  const memberships = Array.isArray(data) ? data as Array<{
    id?: string
    business_id?: string
    role?: string
    is_active?: boolean
  }> : []
  const matches = memberships.filter((membership) =>
    membership.business_id === businessId && membership.is_active === true && !!membership.id,
  )
  return matches.length === 1 ? matches[0] : null
}

async function resolveBusinessTools(
  businessId: string,
  staffId: string,
  bypassFunctionalRoleFilter = false,
): Promise<Set<ToolKey>> {
  const { data: ent, error: entitlementError } = await supabase
    .from('business_entitlements')
    .select('features')
    .eq('business_id', businessId)
    .maybeSingle()
  if (entitlementError) throw entitlementError

  const planTools = derivePlanTools(ent?.features as any)
  // Owners/admins bypass functional-role filtering, not the business plan.
  if (bypassFunctionalRoleFilter) return planTools

  const { data: roleData, error: roleError } = await supabase
    .from('staff_functional_roles')
    .select(`
      functional_role_id,
      functional_roles (
        functional_role_tools (tool_key)
      )
    `)
    .eq('staff_id', staffId)
  if (roleError) throw roleError

  const allowedTools = new Set<ToolKey>()
  for (const assignment of (roleData || []) as RoleToolAssignment[]) {
    for (const role of assignment.functional_roles || []) {
      for (const item of role.functional_role_tools || []) {
        allowedTools.add(item.tool_key as ToolKey)
      }
    }
  }

  // A missing functional-role assignment means the legacy plan-only default.
  // When assignments exist, the result is the intersection of plan and role.
  return allowedTools.size === 0
    ? planTools
    : new Set(Array.from(planTools).filter((tool) => allowedTools.has(tool)))
}

export function useToolAccess(tool: ToolKey): UseToolAccessResult {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [resolved, setResolved] = useState<{ key: string; hasAccess: boolean; error: string | null } | null>(null)
  const key = activeBusinessId ? `${activeBusinessId}:${tool}` : ''

  useEffect(() => {
    if (businessLoading) return
    if (!activeBusinessId || !key) {
      setResolved(null)
      return
    }

    let active = true
    setResolved(null)
    ;(async () => {
      try {
        const membership = await resolveActiveMembership(activeBusinessId)
        if (!membership?.id) {
          if (active) setResolved({ key, hasAccess: false, error: null })
          return
        }

        const tools = await resolveBusinessTools(
          activeBusinessId,
          membership.id,
          PRIVILEGED_ROLES.includes(membership.role || ''),
        )
        if (active) setResolved({ key, hasAccess: tools.has(tool), error: null })
      } catch (err) {
        console.error('Error checking tool access:', err)
        if (active) setResolved({ key, hasAccess: false, error: 'Failed to verify tool access' })
      }
    })()
    return () => { active = false }
  }, [activeBusinessId, businessLoading, key, tool])

  const current = resolved?.key === key ? resolved : null
  return {
    hasAccess: current?.hasAccess ?? false,
    loading: businessLoading || (!!key && !current),
    error: current?.error ?? null,
  }
}

// Hook to get all tools the current user can access in the active business.
export function useAccessibleTools(): { tools: ToolKey[]; loading: boolean } {
  const { activeBusinessId, loading: businessLoading } = useBusiness()
  const [resolved, setResolved] = useState<{ businessId: string; tools: ToolKey[] } | null>(null)

  useEffect(() => {
    if (businessLoading) return
    if (!activeBusinessId) {
      setResolved(null)
      return
    }

    let active = true
    setResolved(null)
    ;(async () => {
      try {
        const membership = await resolveActiveMembership(activeBusinessId)
        if (!membership?.id) {
          if (active) setResolved({ businessId: activeBusinessId, tools: [] })
          return
        }

        const tools = Array.from(await resolveBusinessTools(
          activeBusinessId,
          membership.id,
          PRIVILEGED_ROLES.includes(membership.role || ''),
        ))
        if (active) setResolved({ businessId: activeBusinessId, tools })
      } catch (err) {
        console.error('Error resolving accessible tools:', err)
        if (active) setResolved({ businessId: activeBusinessId, tools: [] })
      }
    })()
    return () => { active = false }
  }, [activeBusinessId, businessLoading])

  const tools = resolved?.businessId === activeBusinessId ? resolved.tools : []
  return { tools, loading: businessLoading || (!!activeBusinessId && resolved?.businessId !== activeBusinessId) }
}
