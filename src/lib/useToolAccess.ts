import { useEffect, useState } from 'react'
import { useAuth } from './AuthContext'
import { supabase } from './supabase'
import { TOOLS, type ToolKey } from './toolRegistry'
import { resolveAuthorizedTools } from './toolAccessPolicy'
export { TOOLS, type ToolKey } from './toolRegistry'
export { resolveAuthorizedTools, isToolActiveForUser } from './toolAccessPolicy'

/** Roles that bypass functional-role filtering, but never subscription entitlements. */
const PRIVILEGED_ROLES = ['owner', 'admin', 'business_owner', 'super_admin']

/** Tools available on every plan; paid capabilities must still be explicitly entitled. */
export const BASE_TOOLS: ToolKey[] = [
  'dashboard', 'crm', 'projects', 'people', 'tasks', 'calendar',
  'chat', 'settings', 'notifications',
]

/** Resolve plan entitlements from the business subscription feature flags. */
export function derivePlanTools(features: Record<string, boolean> | null | undefined): Set<ToolKey> {
  const enabled = new Set<ToolKey>(BASE_TOOLS)
  if (!features) return enabled

  const featureToTools: Record<string, ToolKey[]> = {
    inventory: ['inventory'],
    accounting: ['accounting'],
    finance: ['finance'],
    projects: ['projects'],
    tickets: ['tickets'],
    reports: ['reports'],
    automations: ['automations'],
    campaigns: ['campaigns'],
    api: ['api'],
    sso: ['sso'],
    branding: ['branding'],
    portal: ['portal'],
    // Canonical plan-feature keys used by get_plan_features().
    time_tracking: ['time-tracking'],
    invoicing: ['finance', 'payments', 'accounting'],
    payments: ['payments'],
    multi_currency: ['cashflow'],
    social_media: ['social'],
    support_tickets: ['tickets'],
    live_chat: ['chat'],
    knowledge_base: ['knowledge'],
    recognition: ['merit', 'social-recognition'],
    api_access: ['api'],
    custom_branding: ['branding'],
    advanced_analytics: ['reports'],
  }

  for (const [feature, tools] of Object.entries(featureToTools)) {
    if (features[feature] === true) tools.forEach(tool => enabled.add(tool))
  }
  return enabled
}

function isMissingRoleSchema(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false
  const value = error as { code?: string; message?: string; details?: string }
  const code = value.code ?? ''
  const message = `${value.message ?? ''} ${value.details ?? ''}`
  return ['42P01', '42703', '42883', 'PGRST202', 'PGRST205'].includes(code) ||
    /could not find the table|relation .* does not exist|schema cache.*staff_functional_roles/i.test(message)
}

type RoleToolRow = {
  functional_roles?: Array<{ tools?: string[] | null }> | null
}

function roleToolKeys(rows: RoleToolRow[] | null): string[] {
  return (rows ?? []).flatMap(row =>
    (row.functional_roles ?? []).flatMap(role => role.tools ?? []),
  )
}

/** Check whether the current staff member may access a tool. */
export function useToolAccess(tool: ToolKey) {
  const { staff } = useAuth()
  const [hasAccess, setHasAccess] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    let cancelled = false
    const check = async () => {
      setLoading(true)
      setHasAccess(false)
      setError(null)

      if (!staff) {
        setLoading(false)
        return
      }

      const privileged = PRIVILEGED_ROLES.includes(staff.role ?? '')
      const { data: ent, error: entitlementError } = await supabase
        .from('business_entitlements')
        .select('features')
        .eq('business_id', staff.business_id)
        .maybeSingle()

      const entitlementWarning = entitlementError
        ? 'Avenize could not verify this workspace subscription. Only core plan tools can be considered until access is confirmed.'
        : null
      const planTools = entitlementError
        ? new Set<ToolKey>(BASE_TOOLS)
        : derivePlanTools(ent?.features as Record<string, boolean> | null)

      if (!planTools.has(tool)) {
        if (!cancelled) {
          setError(entitlementWarning)
          setLoading(false)
        }
        return
      }

      if (privileged) {
        if (!cancelled) {
          setHasAccess(true)
          setError(entitlementWarning)
          setLoading(false)
        }
        return
      }

      const { data: roleData, error: roleError } = await supabase
        .from('staff_functional_roles')
        .select('functional_roles(tools)')
        .eq('staff_id', staff.id)

      if (roleError) {
        if (!cancelled) {
          const missingSchema = isMissingRoleSchema(roleError)
          setHasAccess(missingSchema && BASE_TOOLS.includes(tool) && planTools.has(tool))
          const roleWarning = missingSchema
            ? 'Role permissions are not available in this workspace yet. Only core tools are available until they are configured.'
            : 'Avenize could not verify your role permissions. This tool is temporarily unavailable; refresh to try again.'
          setError([entitlementWarning, roleWarning].filter(Boolean).join(' '))
          setLoading(false)
        }
        return
      }

      const hasAssignments = (roleData ?? []).length > 0
      const allowed = resolveAuthorizedTools(planTools, roleToolKeys(roleData), hasAssignments, false)
      if (!cancelled) {
        setHasAccess(allowed.includes(tool))
        setError(entitlementWarning)
        setLoading(false)
      }
    }

    void check()
    return () => { cancelled = true }
  }, [staff, tool])

  return { hasAccess, loading, error }
}

/** Resolve all tools accessible to the current staff member. */
export function useAccessibleTools(): { tools: ToolKey[]; loading: boolean; error: string | null } {
  const { staff } = useAuth()
  const [tools, setTools] = useState<ToolKey[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    let cancelled = false
    const load = async () => {
      setLoading(true)
      setTools([])
      setError(null)

      if (!staff) {
        setLoading(false)
        return
      }

      const privileged = PRIVILEGED_ROLES.includes(staff.role ?? '')
      const { data: ent, error: entitlementError } = await supabase
        .from('business_entitlements')
        .select('features')
        .eq('business_id', staff.business_id)
        .maybeSingle()

      const entitlementWarning = entitlementError
        ? 'Avenize could not verify this workspace subscription. Only core plan tools can be considered until access is confirmed.'
        : null
      const planTools = entitlementError
        ? new Set<ToolKey>(BASE_TOOLS)
        : derivePlanTools(ent?.features as Record<string, boolean> | null)

      if (privileged) {
        if (!cancelled) {
          setTools([...planTools])
          setError(entitlementWarning)
          setLoading(false)
        }
        return
      }

      const { data: roleData, error: roleError } = await supabase
        .from('staff_functional_roles')
        .select('functional_roles(tools)')
        .eq('staff_id', staff.id)

      if (roleError) {
        if (!cancelled) {
          const missingSchema = isMissingRoleSchema(roleError)
          setTools(missingSchema ? BASE_TOOLS.filter(tool => planTools.has(tool)) : [])
          const roleWarning = missingSchema
            ? 'Role permissions are not configured in this workspace yet. Only core tools are shown until they are available.'
            : 'Avenize could not verify your role permissions. Workspace tools are temporarily hidden; refresh to try again.'
          setError([entitlementWarning, roleWarning].filter(Boolean).join(' '))
          setLoading(false)
        }
        return
      }

      const hasAssignments = (roleData ?? []).length > 0
      const allowed = resolveAuthorizedTools(planTools, roleToolKeys(roleData), hasAssignments, false)
      if (!cancelled) {
        setTools(allowed)
        setError(entitlementWarning)
        setLoading(false)
      }
    }

    void load()
    return () => { cancelled = true }
  }, [staff])

  return { tools, loading, error }
}

/** Get the complete list of available tools (for configuration UI). */
export function getAllTools() {
  return TOOLS
}
