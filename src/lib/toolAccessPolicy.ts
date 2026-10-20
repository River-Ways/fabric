/**
 * Resolve the navigation tool set from plan entitlements and assigned functional
 * roles. Role assignments can only narrow the plan set, never expand it.
 *
 * An empty assignment list preserves the established plan-only experience.
 * This helper is presentation logic only; server authorization and RLS remain
 * authoritative.
 */
export type ToolRoleAssignment = {
  functional_roles?: Array<{
    functional_role_tools?: Array<{ tool_key: string }>
  }>
}

export function intersectEntitledToolsWithRoles<T extends string>(
  planTools: readonly T[],
  assignments: readonly ToolRoleAssignment[],
): T[] {
  if (assignments.length === 0) return [...planTools]

  const roleTools = new Set<string>()
  for (const assignment of assignments) {
    for (const role of assignment.functional_roles || []) {
      for (const item of role.functional_role_tools || []) {
        roleTools.add(item.tool_key)
      }
    }
  }

  return planTools.filter(tool => roleTools.has(tool))
}
