export type TransactionalEmailTemplate = 'welcome' | 'invite'

export function canQueueTransactionalEmail(
  role: unknown,
  template: unknown,
  inviteRole?: unknown,
): boolean {
  const normalizedRole = typeof role === 'string' ? role.toLowerCase() : ''
  if (template === 'welcome') return normalizedRole === 'owner'
  if (template !== 'invite') return false
  if (normalizedRole === 'owner' || normalizedRole === 'admin') return true
  if (normalizedRole === 'manager') {
    const assignedRole = typeof inviteRole === 'string' ? inviteRole.toLowerCase() : ''
    return assignedRole === 'team_lead' || assignedRole === 'staff'
  }
  return false
}

export function createTeamInviteUrl(token: unknown): string | null {
  if (typeof token !== 'string' || !/^[0-9a-f]{64}$/i.test(token)) return null
  return `https://app.avenize.com/join/${token}`
}
