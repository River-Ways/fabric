/**
 * Organization-level privacy controls are restricted to active group owners
 * and group admins. Business staff roles are a separate authorization domain.
 */
export function canManageOrganizationPrivacy(role: string | null | undefined): boolean {
  return role === 'group_owner' || role === 'group_admin'
}
