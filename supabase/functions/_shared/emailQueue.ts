export type TransactionalEmailTemplate = 'welcome' | 'invite'

export function canQueueTransactionalEmail(role: unknown, template: unknown): boolean {
  const normalizedRole = typeof role === 'string' ? role.toLowerCase() : ''
  if (template === 'welcome') return normalizedRole === 'owner'
  if (template === 'invite') return normalizedRole === 'owner' || normalizedRole === 'admin'
  return false
}

export function createTeamInviteUrl(token: unknown): string | null {
  if (typeof token !== 'string' || !/^[0-9a-f]{64}$/i.test(token)) return null
  return `https://app.avenize.com/join/${token}`
}
