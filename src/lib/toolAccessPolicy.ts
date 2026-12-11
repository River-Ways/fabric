/**
 * Resolve navigation/tool visibility without allowing functional roles to
 * grant features that the workspace plan does not include.
 *
 * An empty role set means no functional-role restriction has been assigned;
 * callers must not use an empty set to represent a failed permission lookup.
 */
export function resolvePlanRoleTools<T extends string>(
  planTools: ReadonlySet<T>,
  roleTools: ReadonlySet<string>,
): T[] {
  if (roleTools.size === 0) return Array.from(planTools)
  return Array.from(planTools).filter((tool) => roleTools.has(tool))
}
