import { useEffect, useState } from 'react'
import { useAuth } from './AuthContext'
import { supabase } from './supabase'
import { TOOLS, type ToolKey } from './toolRegistry'

/** Roles that bypass functional-role filtering, but never subscription entitlements. */
const PRIVILEGED_ROLES = ['owner', 'admin', 'business_owner', 'super_admin']

/** Tools available on every plan; paid capabilities must still be explicitly entitled. */
export const BASE_TOOLS: ToolKey[] = [
  'dashboard', 'crm', 'people', 'tasks', 'calendar',
  'chat', 'knowledge', 'settings', 'notifications',
]

/** Resolve plan entitlements from the business subscription feature flags. */
export function derivePlanTools(features: Record<string, boolean> | null | undefined): Set<ToolKey> {
  const enabled = new Set<ToolKey>(BASE_TOOLS)
  if (!features) return enabled

  const featureToTool: Record<string, ToolKey> = {
    inventory: 'inventory', accounting: 'accounting', finance: 'finance',
    projects: 'projects', tickets: 'tickets', reports: 'reports',
    automations: 'automations', campaigns: 'campaigns', api: 'api',
    sso: 'sso', branding: 'branding', portal: 'portal',
  }

  for (const [feature, tool] of Object.entries(featureToTool)) {
    if (features[feature] === true) enabled.add(tool)
  }
  return enabled
}

/**
 * Functional roles narrow plan-enabled tools. Privileged roles bypass only that
 * functional-role filter; neither role nor user preference can grant a tool
 * outside the business plan. No role assignments retain the legacy plan-only
 * experience; an assigned role with no tool grants remains restricted.
 */
export function resolveAuthorizedTools(
  planTools: Iterable<ToolKey>,
  roleToolKeys: Iterable<string>,
  hasRoleAssignments: boolean,
  isPrivileged: boolean,
): ToolKey[] {
  const plan = new Set(planTools)
  if (isPrivileged || !hasRoleAssignments) return [...plan]
  const roleTools = new Set(roleToolKeys)
  return [...plan].filter(tool => roleTools.has(tool))
}

/** Personal selection can hide an authorised tool, but can never grant access. */
export function isToolActiveForUser(
  key: ToolKey,
  authorizedTools: ToolKey[],
  selectedTools: ToolKey[],
  selectionCompleted: boolean,
): boolean {
  return authorizedTools.includes(key) &&
    (!selectionCompleted || selectedTools.length === 0 || selectedTools.includes(key))
}

function isMissingRoleSchema(error: unknown): boolean {
  if (!error || typeof error !== 'object') return false
  const value = error as { code?: string; message?: string; details?: string }
  const code = value.code ?? ''
  const message = `${value.message ?? ''} ${value.details ?? ''}`
  return ['42P01', '42703', '42883', 'PGRST202', 'PGRST205'].includes(code) ||
    /could not find the table|relation .* does not exist|schema cache.*staff_functional_roles/i.test(message)
}

function roleToolKeys(rows: Array<{ functional_roles?: { tools?: string[] } | null }> | null): string[] {
  return (rows ?? []).flatMap(row => row.functional_roles?.tools ?? [])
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

      const planTools = derivePlanTools(ent?.features as Record<string, boolean> | null)
      if (entitlementError) {
        if (!cancelled) {
          setHasAccess(BASE_TOOLS.includes(tool))
          setError('Avenize could not verify this workspace subscription. Paid tools remain unavailable until access is confirmed.')
          setLoading(false)
        }
        return
      }

      if (!planTools.has(tool)) {
        if (!cancelled) setLoading(false)
        return
      }

      if (privileged) {
        if (!cancelled) {
          setHasAccess(true)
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
          setError(missingSchema
            ? 'Role permissions are not available in this workspace yet. Only core tools are available until they are configured.'
            : 'Avenize could not verify your role permissions. This tool is temporarily unavailable; refresh to try again.')
          setLoading(false)
        }
        return
      }

      const hasAssignments = (roleData ?? []).length > 0
      const allowed = resolveAuthorizedTools(planTools, roleToolKeys(roleData), hasAssignments, false)
      if (!cancelled) {
        setHasAccess(allowed.includes(tool))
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

      const planTools = derivePlanTools(ent?.features as Record<string, boolean> | null)
      if (entitlementError) {
        if (!cancelled) {
          setTools(BASE_TOOLS)
          setError('Avenize could not verify this workspace subscription. Only core tools are shown until access is confirmed.')
          setLoading(false)
        }
        return
      }

      if (privileged) {
        if (!cancelled) {
          setTools([...planTools])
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
          setError(missingSchema
            ? 'Role permissions are not configured in this workspace yet. Only core tools are shown until they are available.'
            : 'Avenize could not verify your role permissions. Workspace tools are temporarily hidden; refresh to try again.')
          setLoading(false)
        }
        return
      }

      const hasAssignments = (roleData ?? []).length > 0
      const allowed = resolveAuthorizedTools(planTools, roleToolKeys(roleData), hasAssignments, false)
      if (!cancelled) {
        setTools(allowed)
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
