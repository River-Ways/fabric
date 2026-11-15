/**
 * Pure authorization policy helpers shared by tool-access hooks and regression tests.
 * Organization visibility is not a direct staff identity and never grants tools.
 */
export interface DirectStaffIdentity {
  id?: string | null
  business_id?: string | null
  role?: string | null
}

export function hasDirectStaffIdentityForBusiness(
  staff: DirectStaffIdentity | null | undefined,
  businessId: string | null | undefined,
): boolean {
  return Boolean(staff?.id && businessId && staff.business_id === businessId)
}

export function isPrivilegedBusinessRole(role: string | null | undefined): boolean {
  return role === 'owner' || role === 'admin'
}

/** A role assignment narrows plan access; no assignments preserve legacy plan-only access. */
export function resolveEffectiveToolSet<T>(
  planTools: Set<T>,
  roleTools: Set<T>,
): Set<T> {
  if (roleTools.size === 0) return new Set(planTools)
  return new Set(Array.from(planTools).filter((tool) => roleTools.has(tool)))
}
