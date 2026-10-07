export type PasswordIdentityState = 'password' | 'oauth' | 'unknown'

export type PasswordIdentity = {
  provider?: string | null
}

/**
 * Resolve whether the authenticated account has a password-capable email identity.
 * Identity lookup failures remain unknown; they must never be treated as OAuth-only,
 * because doing so would bypass the current-password requirement.
 */
export function resolvePasswordIdentityState(
  identities: PasswordIdentity[] | null | undefined,
  error?: unknown | null,
): PasswordIdentityState {
  if (error) return 'unknown'
  return identities?.some(identity => identity.provider === 'email') ? 'password' : 'oauth'
}
