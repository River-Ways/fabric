export interface PreSignupContext {
  businessName?: string | null
  fullName?: string | null
  industry?: string | null
  teamSize?: string | null
  firstWin?: string | null
  capturedAt?: string | null
}

interface ContextStorage {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
  removeItem(key: string): void
}

const KEY = 'avenize_pre_signup'

function getSessionStorage(): ContextStorage | null {
  if (typeof window === 'undefined') return null
  try { return window.sessionStorage } catch { return null }
}

export function readPreSignupContext(storage: ContextStorage | null = getSessionStorage()): PreSignupContext | null {
  if (!storage) return null
  try {
    const raw = storage.getItem(KEY)
    if (!raw) return null
    const value = JSON.parse(raw) as PreSignupContext
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null
    return {
      businessName: typeof value.businessName === 'string' ? value.businessName.slice(0, 160) : null,
      fullName: typeof value.fullName === 'string' ? value.fullName.slice(0, 160) : null,
      industry: typeof value.industry === 'string' ? value.industry.slice(0, 80) : null,
      teamSize: typeof value.teamSize === 'string' ? value.teamSize.slice(0, 40) : null,
      firstWin: typeof value.firstWin === 'string' ? value.firstWin.slice(0, 40) : null,
      capturedAt: typeof value.capturedAt === 'string' ? value.capturedAt.slice(0, 40) : null,
    }
  } catch {
    return null
  }
}

export function writePreSignupContext(
  context: PreSignupContext,
  storage: ContextStorage | null = getSessionStorage(),
): void {
  if (!storage) return
  try {
    storage.setItem(KEY, JSON.stringify({
      businessName: context.businessName?.trim().slice(0, 160) ?? null,
      fullName: context.fullName?.trim().slice(0, 160) ?? null,
      industry: context.industry?.slice(0, 80) ?? null,
      teamSize: context.teamSize?.slice(0, 40) ?? null,
      firstWin: context.firstWin?.slice(0, 40) ?? null,
      capturedAt: context.capturedAt ?? new Date().toISOString(),
    }))
  } catch {
    // OAuth still works; the user can complete any missing profile fields later.
  }
}

export function clearPreSignupContext(storage: ContextStorage | null = getSessionStorage()): void {
  if (!storage) return
  try { storage.removeItem(KEY) } catch { /* best effort */ }
}
