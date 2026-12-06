const PENDING_INVITE_KEY = 'avenize_pending_invite'

type InviteStorage = Pick<Storage, 'getItem' | 'setItem' | 'removeItem'>

export function readPendingInviteToken(storage: InviteStorage): string | null {
  try {
    const value = JSON.parse(storage.getItem(PENDING_INVITE_KEY) || 'null') as { token?: unknown } | null
    return typeof value?.token === 'string' && value.token.trim().length > 0
      ? value.token
      : null
  } catch {
    return null
  }
}

export function storePendingInviteToken(token: string, storage: InviteStorage): boolean {
  if (!token.trim()) return false
  try {
    storage.setItem(PENDING_INVITE_KEY, JSON.stringify({ token, capturedAt: Date.now() }))
    return true
  } catch {
    return false
  }
}

export function clearPendingInvite(storage: InviteStorage): void {
  try {
    storage.removeItem(PENDING_INVITE_KEY)
  } catch {
    // Membership has already been accepted; cleanup must not undo it.
  }
}
