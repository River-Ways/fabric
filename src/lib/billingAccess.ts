export function hasBillingManagementAccess(role?: string | null): boolean {
  return role === 'owner' || role === 'admin'
}
