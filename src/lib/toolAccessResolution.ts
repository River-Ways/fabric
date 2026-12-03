export interface RoleToolAssignment {
  functional_role_id?: string
  functional_roles?: Array<{
    functional_role_tools?: Array<{ tool_key: string }>
  }>
}

/**
 * Resolve the intersection of plan entitlements and functional-role grants.
 * An absent assignment is the documented plan-only default. A failed query
 * is NOT equivalent to an absent assignment: callers pass null and fail closed.
 */
export function resolveAccessibleTools<T extends string>(
  planTools: ReadonlySet<T>,
  assignments: readonly RoleToolAssignment[] | null,
): T[] {
  if (assignments === null) return []
  if (assignments.length === 0) return Array.from(planTools)

  const roleTools = new Set<string>()
  for (const assignment of assignments) {
    for (const role of assignment.functional_roles ?? []) {
      for (const tool of role.functional_role_tools ?? []) roleTools.add(tool.tool_key)
    }
  }
  return Array.from(planTools).filter((tool) => roleTools.has(tool))
}

export function hasResolvedToolAccess<T extends string>(
  tool: T,
  planTools: ReadonlySet<T>,
  assignments: readonly RoleToolAssignment[] | null,
): boolean {
  return resolveAccessibleTools(planTools, assignments).includes(tool)
}
