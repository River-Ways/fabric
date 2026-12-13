/**
 * Resolve navigation/tool visibility without allowing functional roles to
 * grant features that the workspace plan does not include.
 *
 * A null role set means no functional role is assigned. An empty set means a
 * role is assigned but grants no tools, so access must remain restricted.
 */
export function resolvePlanRoleTools<T extends string>(
  planTools: ReadonlySet<T>,
  roleTools: ReadonlySet<string> | null,
): T[] {
  if (roleTools === null) return Array.from(planTools)
  return Array.from(planTools).filter((tool) => roleTools.has(tool))
}


export type FunctionalRoleToolAssignment = {
  functional_roles?: {
    functional_role_tools?: Array<{ tool_key?: unknown }> | null
  } | Array<{
    functional_role_tools?: Array<{ tool_key?: unknown }> | null
  }> | null
}

/**
 * PostgREST returns a many-to-one nested relation as an object and a
 * one-to-many relation as an array. Accept both shapes so a valid role
 * assignment never crashes navigation permission resolution.
 */
export function collectFunctionalRoleTools(
  assignments: readonly FunctionalRoleToolAssignment[],
): Set<string> {
  const allowed = new Set<string>()
  for (const assignment of assignments) {
    const relation = assignment.functional_roles
    const roles = Array.isArray(relation) ? relation : relation ? [relation] : []
    for (const role of roles) {
      for (const item of role.functional_role_tools ?? []) {
        if (typeof item?.tool_key === 'string' && item.tool_key.length > 0) {
          allowed.add(item.tool_key)
        }
      }
    }
  }
  return allowed
}
