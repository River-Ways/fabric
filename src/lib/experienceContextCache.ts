// Shared in-memory cache for business-scoped experience profiles.
// Kept separate from React contexts to avoid a BusinessContext/useExperienceContext
// module cycle when business switching invalidates cached experience data.
export const businessProfileCache = new Map<string, unknown>()

export function clearExperienceContextCache(): void {
  businessProfileCache.clear()
}
