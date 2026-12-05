export type VerifiedInviteInfo = {
  businessId: string
  businessName: string
  role: string
  email: string
  invitedByName: string
  valid: boolean
  expiresAt: string | null
}

/**
 * get_invite_info is an authenticated RPC whose RETURNS TABLE columns retain
 * their p_ parameter names. Normalize that database contract at the boundary.
 */
export function normalizeInviteInfo(data: unknown): VerifiedInviteInfo | null {
  const row = Array.isArray(data) ? data[0] : data
  if (!row || typeof row !== 'object') return null

  const value = row as Record<string, unknown>
  const businessId = typeof value.p_business_id === 'string' ? value.p_business_id : ''
  const businessName = typeof value.p_business_name === 'string' ? value.p_business_name : ''
  const role = typeof value.p_role === 'string' ? value.p_role : ''
  const email = typeof value.p_email === 'string' ? value.p_email : ''

  if (!businessId || !businessName || !role || !email) return null

  return {
    businessId,
    businessName,
    role,
    email,
    invitedByName: typeof value.p_invited_by_name === 'string' ? value.p_invited_by_name : 'Workspace administrator',
    valid: value.p_valid === true,
    expiresAt: typeof value.p_expires_at === 'string' ? value.p_expires_at : null,
  }
}

export function inviteEmailMatches(invite: VerifiedInviteInfo, userEmail?: string | null): boolean {
  return !!userEmail
    && invite.email.trim().toLowerCase() === userEmail.trim().toLowerCase()
}

export function inviteRoleLabel(role: string): string {
  const labels: Record<string, string> = {
    owner: 'Owner',
    admin: 'Administrator',
    manager: 'Manager',
    team_lead: 'Team lead',
    staff: 'Team member',
  }
  return labels[role] ?? role.replace(/[_-]+/g, ' ').replace(/\b\w/g, (letter) => letter.toUpperCase())
}

export function inviteRoleAllowed(role: string): boolean {
  return ['admin', 'manager', 'team_lead', 'staff'].includes(role.trim().toLowerCase())
}
