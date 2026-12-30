export type CoreRole = 'owner' | 'admin' | 'manager' | 'team_lead' | 'staff'

export type StaffRoleState = {
  active_role: CoreRole | null
  effective_role: CoreRole
  held_roles: CoreRole[]
}

const CORE_ROLES: readonly CoreRole[] = ['owner', 'admin', 'manager', 'team_lead', 'staff']

function isCoreRole(value: unknown): value is CoreRole {
  return typeof value === 'string' && CORE_ROLES.includes(value as CoreRole)
}

/**
 * Resolve UI role state from the server-authoritative get_staff_roles RPC.
 *
 * active_role is only a presentation persona. It must never grant a role the
 * user does not actually hold. When the RPC is unavailable or unauthorized,
 * fail closed to the primary role and discard any non-primary active persona.
 */
export function resolveStaffRoleState(
  primaryValue: unknown,
  activeValue: unknown,
  roleData: unknown,
): StaffRoleState {
  const primary: CoreRole = isCoreRole(primaryValue) ? primaryValue : 'staff'
  const payload = roleData && typeof roleData === 'object'
    ? roleData as { authorized?: unknown; roles?: unknown; effective?: unknown }
    : null

  const authorized = payload?.authorized === true
  const heldRoles = authorized && Array.isArray(payload?.roles)
    ? [...new Set(payload.roles.filter(isCoreRole))]
    : [primary]

  if (!heldRoles.includes(primary)) heldRoles.unshift(primary)

  const effectiveRole = authorized && isCoreRole(payload?.effective)
    ? payload.effective
    : primary

  const activeRole = isCoreRole(activeValue) && heldRoles.includes(activeValue)
    ? activeValue
    : null

  return {
    active_role: activeRole,
    effective_role: effectiveRole,
    held_roles: heldRoles,
  }
}
