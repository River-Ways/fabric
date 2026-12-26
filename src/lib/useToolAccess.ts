/**
 * Tool Access Hook
 * Checks if current staff member has access to a specific tool/module.
 * Combines plan entitlements + functional role access.
 *
 * IMPORTANT: this is a navigation/UX guard only. Database RLS and RPC
 * authorization remain the security boundary for protected data and actions.
 */

import { useState, useEffect, useCallback } from 'react'
import { supabase } from './supabase'
import { useAuth } from './AuthContext'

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

const BASE_TOOLS: ToolKey[] = ['dashboard', 'crm', 'people', 'tasks', 'settings', 'approvals', 'calendar', 'events', 'meetings']
const PRIVILEGED_ROLES = ['owner', 'admin']

interface UseToolAccessResult {
  hasAccess: boolean
  loading: boolean
  error: string | null
}

type RoleToolAssignment = {
  functional_role_id?: string
  functional_roles?: Array<{
    functional_role_tools?: Array<{ tool_key: string }>
  }>
}

function derivePlanTools(features: Record<string, boolean> | null | undefined): Set<ToolKey> {
  const set = new Set<ToolKey>(BASE_TOOLS)
  if (!features) return set
  for (const [feature, on] of Object.entries(features)) {
    if (on && feature in FEATURE_TO_TOOLS) {
      for (const tool of FEATURE_TO_TOOLS[feature]) set.add(tool)
    }
  }
  return set
}

/**
 * Pure policy helpers are exported so plan/role intersection can be
 * regression-tested without a live Supabase session.
 */
export function resolveAccessibleTools(
  planTools: ReadonlySet<ToolKey>,
  roleAccess: { assigned: boolean; tools: ReadonlySet<string> },
): ToolKey[] {
  return roleAccess.assigned
    ? Array.from(planTools).filter(tool => roleAccess.tools.has(tool))
    : Array.from(planTools)
}

export function canAccessTool(
  tool: ToolKey,
  planTools: ReadonlySet<ToolKey>,
  roleAccess: { assigned: boolean; tools: ReadonlySet<string> },
): boolean {
  return planTools.has(tool) && (!roleAccess.assigned || roleAccess.tools.has(tool))
}

async function loadPlanTools(businessId: string): Promise<Set<ToolKey>> {
  const { data, error } = await supabase
    .from('business_entitlements')
    .select('features')
    .eq('business_id', businessId)
    .maybeSingle()

  if (error) throw new Error('Unable to verify business entitlements')
  return derivePlanTools(data?.features as Record<string, boolean> | null)
}

async function loadFunctionalRoleTools(staffId: string): Promise<{ assigned: boolean; tools: Set<string> }> {
  const { data, error } = await supabase
    .from('staff_functional_roles')
    .select(`
      functional_role_id,
      functional_roles (
        functional_role_tools (tool_key)
      )
    `)
    .eq('staff_id', staffId)

  if (error) throw new Error('Unable to verify functional-role permissions')

  const assignments = (data || []) as RoleToolAssignment[]
  const tools = new Set<string>()
  for (const assignment of assignments) {
    for (const role of assignment.functional_roles || []) {
      for (const tool of role.functional_role_tools || []) tools.add(tool.tool_key)
    }
  }
  return { assigned: assignments.length > 0, tools }
}

export function useToolAccess(tool: ToolKey): UseToolAccessResult {
  const { staff } = useAuth()
  const [hasAccess, setHasAccess] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const checkAccess = useCallback(async () => {
    setHasAccess(false)
    setError(null)

    if (!staff?.business_id) {
      setLoading(false)
      return
    }

    setLoading(true)
    try {
      const planTools = await loadPlanTools(staff.business_id)
      if (!planTools.has(tool)) return

      // Owners/admins bypass functional-role restrictions, not subscription limits.
      if (PRIVILEGED_ROLES.includes(staff.role || '')) {
        setHasAccess(true)
        return
      }

      const roleAccess = await loadFunctionalRoleTools(staff.id)
      // No configured functional role preserves the documented plan-default.
      // Once a role is assigned, its permissions can only narrow plan access.
      setHasAccess(canAccessTool(tool, planTools, roleAccess))
    } catch (err) {
      console.error('Error checking tool access:', err)
      setHasAccess(false)
      setError(err instanceof Error ? err.message : 'Unable to verify tool access')
    } finally {
      setLoading(false)
    }
  }, [staff, tool])

  useEffect(() => {
    void checkAccess()
  }, [checkAccess])

  return { hasAccess, loading, error }
}

export function useAccessibleTools(): { tools: ToolKey[]; loading: boolean; error: string | null } {
  const { staff } = useAuth()
  const [tools, setTools] = useState<ToolKey[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    let cancelled = false

    if (!staff?.business_id) {
      setTools([])
      setError(null)
      setLoading(false)
      return
    }

    setTools([])
    setError(null)
    setLoading(true)

    void (async () => {
      try {
        const planTools = await loadPlanTools(staff.business_id)
        if (cancelled) return

        // Owners/admins bypass functional-role restrictions, not plan limits.
        if (PRIVILEGED_ROLES.includes(staff.role || '')) {
          setTools(Array.from(planTools))
          return
        }

        const roleAccess = await loadFunctionalRoleTools(staff.id)
        if (cancelled) return

        // Role permissions never add tools that the plan does not include.
        // No assignment means the business's plan-default tools apply.
        setTools(resolveAccessibleTools(planTools, roleAccess))
      } catch (err) {
        if (cancelled) return
        console.error('Error resolving accessible tools:', err)
        setTools([])
        setError(err instanceof Error ? err.message : 'Unable to verify tool access')
      } finally {
        if (!cancelled) setLoading(false)
      }
    })()

    return () => { cancelled = true }
  }, [staff])

  return { tools, loading, error }
}
