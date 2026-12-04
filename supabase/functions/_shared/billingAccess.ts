export function canManageBillingRole(role: unknown): boolean {
  return typeof role === 'string' && ['owner', 'admin'].includes(role.toLowerCase())
}

export function isActiveStaffMembership(
  staff: { is_active?: boolean | null; active?: boolean | null } | null | undefined,
): boolean {
  return Boolean(staff) && (staff!.is_active ?? staff!.active ?? true)
}
