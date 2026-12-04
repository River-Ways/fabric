export function hasBillingManagementAccess(role?: string | null): boolean {
  return typeof role === 'string' && ['owner', 'admin'].includes(role.toLowerCase())
}
