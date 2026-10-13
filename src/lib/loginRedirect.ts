import type { MembershipState } from './AuthContext'

/**
 * Resolve a post-login destination without permitting external redirects.
 * The upgrade route is public and intentionally outside /app, but its query
 * preserves the plan/billing/currency selected before authentication.
 */
export function resolvePostLoginDestination(
  redirect: string | null | undefined,
  state: MembershipState,
): string {
  if (redirect && redirect.startsWith('/app/') && !redirect.includes('//') && !redirect.includes('\\')) {
    return redirect
  }

  if (redirect && /^\/upgrade(?:\?.*)?$/.test(redirect) && !redirect.includes('\\')) {
    return redirect
  }

  return state === 'onboarding_required' ? '/onboarding' : '/app'
}
