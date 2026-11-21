export type AuthenticatorAssuranceLevel = 'aal1' | 'aal2' | null;

/**
 * A user needs a second-factor challenge only when Supabase Auth says the
 * session can be upgraded from its current level to aal2. Users without an
 * enrolled factor have nextLevel === currentLevel === 'aal1'.
 */
export function needsMfaStepUp(
  currentLevel: AuthenticatorAssuranceLevel,
  nextLevel: AuthenticatorAssuranceLevel,
): boolean {
  return currentLevel !== 'aal2' && nextLevel === 'aal2';
}
