/**
 * Safe, account-scoped onboarding draft persistence.
 *
 * Drafts only contain non-secret setup choices. Passwords, auth tokens,
 * invitation tokens and session data must never be stored here.
 */
export interface OnboardingDraft {
  step: number
  businessName: string
  fullName: string
  jobTitle: string
  industry: string
  firstWin?: 'visibility' | 'sales' | 'operations' | 'finance' | 'people' | null
  selectedColorId: 'midnight' | 'slate' | 'cloud' | null
  selectedTools: string[]
}

interface StoredDraft extends OnboardingDraft {
  version: 1
  savedAt: number
}

interface DraftStorage {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
  removeItem(key: string): void
}

export const ONBOARDING_DRAFT_TTL_MS = 30 * 24 * 60 * 60 * 1000
const DRAFT_PREFIX = 'avenize_onboarding_draft_v1:'
const COLOR_IDS = new Set(['midnight', 'slate', 'cloud'])
const TOOL_IDS = new Set([
  'dashboard', 'crm', 'projects', 'finance', 'quotes', 'payments', 'accounting',
  'people', 'inventory', 'reports', 'tasks', 'campaigns', 'social', 'automations',
  'tickets', 'chat', 'approvals', 'requisitions', 'meetings', 'knowledge', 'calendar',
  'events', 'time-tracking', 'cashflow', 'merit', 'social-recognition', 'api',
  'branding', 'settings',
])

function browserStorage(): DraftStorage | null {
  try {
    return typeof window === 'undefined' ? null : window.localStorage
  } catch {
    return null
  }
}

function draftKey(userId: string): string {
  return DRAFT_PREFIX + userId
}

function normalizeDraft(value: unknown): OnboardingDraft | null {
  if (!value || typeof value !== 'object') return null
  const raw = value as Record<string, unknown>
  const step = Number(raw.step)
  if (!Number.isInteger(step) || step < 0 || step > 5) return null
  const text = (key: string, max: number) =>
    typeof raw[key] === 'string' ? (raw[key] as string).slice(0, max) : ''
  const selectedColorId = typeof raw.selectedColorId === 'string' && COLOR_IDS.has(raw.selectedColorId)
    ? raw.selectedColorId as OnboardingDraft['selectedColorId']
    : null
  const selectedTools = Array.isArray(raw.selectedTools)
    ? [...new Set(raw.selectedTools.filter((item): item is string => typeof item === 'string' && TOOL_IDS.has(item)))].slice(0, 40)
    : []

  return {
    step,
    businessName: text('businessName', 160),
    fullName: text('fullName', 160),
    jobTitle: text('jobTitle', 120),
    industry: text('industry', 80),
    ...(Object.prototype.hasOwnProperty.call(raw, 'firstWin')
      ? { firstWin: ['visibility', 'sales', 'operations', 'finance', 'people'].includes(String(raw.firstWin))
          ? raw.firstWin as NonNullable<OnboardingDraft['firstWin']>
          : null }
      : {}),
    selectedColorId,
    selectedTools,
  }
}

export function readOnboardingDraft(
  userId: string | null | undefined,
  storage: DraftStorage | null = browserStorage(),
  now = Date.now(),
): OnboardingDraft | null {
  if (!userId || !storage) return null
  const key = draftKey(userId)
  try {
    const raw = storage.getItem(key)
    if (!raw) return null
    const stored = JSON.parse(raw) as Partial<StoredDraft>
    if (stored.version !== 1 || typeof stored.savedAt !== 'number' || !Number.isFinite(stored.savedAt)) {
      storage.removeItem(key)
      return null
    }
    if (stored.savedAt > now || now - stored.savedAt > ONBOARDING_DRAFT_TTL_MS) {
      storage.removeItem(key)
      return null
    }
    const normalized = normalizeDraft(stored)
    if (!normalized) storage.removeItem(key)
    return normalized
  } catch {
    try { storage.removeItem(key) } catch { /* storage may be unavailable */ }
    return null
  }
}

export function saveOnboardingDraft(
  userId: string | null | undefined,
  draft: OnboardingDraft,
  storage: DraftStorage | null = browserStorage(),
  now = Date.now(),
): void {
  if (!userId || !storage) return
  const normalized = normalizeDraft(draft)
  if (!normalized) return
  try {
    storage.setItem(draftKey(userId), JSON.stringify({ ...normalized, version: 1, savedAt: now }))
  } catch {
    // Storage quota/private-mode failures must never block onboarding.
  }
}

export function clearOnboardingDraft(
  userId: string | null | undefined,
  storage: DraftStorage | null = browserStorage(),
): void {
  if (!userId || !storage) return
  try { storage.removeItem(draftKey(userId)) } catch { /* best effort */ }
}
