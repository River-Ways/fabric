export type PreSignupContext = {
  industry?: string | null
  teamSize?: string | null
  firstWin?: string | null
  capturedAt?: string | null
}

export function mergePreSignupContext(
  existing: PreSignupContext | null,
  selection?: { teamSize?: string | null; firstWin?: string | null },
  capturedAt = new Date().toISOString(),
): PreSignupContext | null {
  const next = {
    ...(existing ?? {}),
    teamSize: selection?.teamSize ?? existing?.teamSize ?? null,
    firstWin: selection?.firstWin ?? existing?.firstWin ?? null,
    capturedAt,
  }
  return next.industry || next.teamSize || next.firstWin ? next : null
}

/**
 * Persist optional pre-signup discovery context for OAuth round-trips.
 * This data is non-authoritative and must never block account creation:
 * email/password signup also carries it in authenticated signup metadata.
 */
export function readPreSignupContext(): PreSignupContext | null {
  if (typeof window === 'undefined') return null
  try {
    const raw = window.sessionStorage.getItem('avenize_pre_signup')
    if (!raw) return null
    const parsed = JSON.parse(raw) as PreSignupContext
    return parsed && typeof parsed === 'object' ? parsed : null
  } catch {
    return null
  }
}

export function persistPreSignupContext(context: PreSignupContext | null): boolean {
  if (typeof window === 'undefined') return false
  try {
    if (context) window.sessionStorage.setItem('avenize_pre_signup', JSON.stringify(context))
    else window.sessionStorage.removeItem('avenize_pre_signup')
    return true
  } catch {
    return false
  }
}
