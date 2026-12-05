import type { ToolKey } from './toolRegistry'

/**
 * Functional roles narrow plan-enabled tools. Privileged roles bypass only the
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
