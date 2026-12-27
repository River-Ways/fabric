export type AuthRecoverySignal = {
  search: string
  hash?: string
  authEvent?: string | null
}

/**
 * Supabase may signal password recovery through the callback URL or through
 * its PASSWORD_RECOVERY auth event. Support both PKCE and legacy hash URLs.
 */
export function isPasswordRecoverySignal(signal: AuthRecoverySignal): boolean {
  const queryType = new URLSearchParams(signal.search).get('type')
  const fragment = (signal.hash || '').replace(/^#/, '')
  const fragmentType = new URLSearchParams(fragment).get('type')
  return queryType === 'recovery'
    || fragmentType === 'recovery'
    || signal.authEvent === 'PASSWORD_RECOVERY'
}
