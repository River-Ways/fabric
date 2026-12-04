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
): PreSignupContext {
  return {
    ...(existing ?? {}),
    teamSize: selection?.teamSize ?? existing?.teamSize ?? null,
    firstWin: selection?.firstWin ?? existing?.firstWin ?? null,
    capturedAt,
  }
}
