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
 * credential form before an OAuth redirect. Blank values do not erase a
 * previously captured answer. This data is personalization, never authZ.
 */
export function mergePreSignupContext(
  current: PreSignupContext | null,
  updates: Partial<PreSignupContext>,
): PreSignupContext {
  const nonBlankUpdates = Object.fromEntries(
    Object.entries(updates).filter(([, value]) => typeof value === 'string' && value.trim().length > 0),
  ) as Partial<PreSignupContext>
  return { ...(current ?? {}), ...nonBlankUpdates }
}
