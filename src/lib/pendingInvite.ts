const INVITE_TOKEN_PATTERN = /^[a-f0-9]{64}$/i

export function resolvePendingInviteToken(
  callbackToken?: string | null,
  storedInvite?: string | null,
): string | null {
  if (callbackToken && INVITE_TOKEN_PATTERN.test(callbackToken.trim())) return callbackToken.trim()
  if (!storedInvite) return null
  try {
    const parsed = JSON.parse(storedInvite) as { token?: unknown }
    return typeof parsed.token === 'string' && INVITE_TOKEN_PATTERN.test(parsed.token.trim())
      ? parsed.token.trim()
      : null
  } catch {
    return null
  }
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
