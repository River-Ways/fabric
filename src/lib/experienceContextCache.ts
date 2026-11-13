export interface CachedBusinessProfile {
  industry: string | null
  companySize: number
}

export const businessProfileCache = new Map<string, CachedBusinessProfile>()

export function clearExperienceContextCache() {
  businessProfileCache.clear()
}
