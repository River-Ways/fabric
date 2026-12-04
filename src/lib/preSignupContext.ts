export type PreSignupContext = {
  businessName?: string | null
  fullName?: string | null
  industry?: string | null
  teamSize?: string | null
  firstWin?: string | null
  capturedAt?: string | null
}

/**
 * Preserve pre-signup discovery context while adding fields collected on the
 * credential form before an OAuth redirect. This data is only onboarding
 * personalization; it is never used for authorization.
 */
export function mergePreSignupContext(
  current: PreSignupContext | null,
  updates: Partial<PreSignupContext>,
): PreSignupContext {
  return { ...(current ?? {}), ...updates }
}
