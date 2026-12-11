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
