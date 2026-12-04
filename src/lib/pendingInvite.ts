const INVITE_TOKEN_PATTERN = /^[a-f0-9]{64}$/i

/** Invitation authority stays in the canonical callback URL, never browser storage. */
export function resolvePendingInviteToken(callbackToken?: string | null): string | null {
  if (!callbackToken) return null
  const token = callbackToken.trim()
  return INVITE_TOKEN_PATTERN.test(token) ? token : null
}

export function preserveInviteTokenInRedirect(canonical: string, requested?: string): string {
  if (!requested) return canonical
  try {
    const requestedUrl = new URL(requested, canonical)
    const token = requestedUrl.searchParams.get('token')
    if (!token || !INVITE_TOKEN_PATTERN.test(token)) return canonical
    const destination = new URL(canonical)
    destination.searchParams.set('token', token)
    return destination.toString()
  } catch {
    return canonical
  }
}
