/**
 * Organization-level privacy controls require an active group owner/admin.
 * Business staff roles are a separate authorization domain.
 */
export function canManageOrganizationPrivacy(
  role: string | null | undefined,
  isActive: boolean | null | undefined,
): boolean {
  return isActive === true && (role === 'group_owner' || role === 'group_admin')
}
