export type GrowthToolResult = {
  toolId: string
  toolTitle: string
  label: string
  value: string
  note: string
  createdAt: number
}

const PENDING_RESULT_KEY = 'avenize_growth_pending_result'
const ANONYMOUS_ATTEMPT_KEY = 'avenize_growth_anonymous_attempt'
const RESULT_TTL_MS = 30 * 60 * 1000

export function hasUsedAnonymousGrowthSession(): boolean {
  try { return window.localStorage.getItem(ANONYMOUS_ATTEMPT_KEY) === '1' } catch { return true }
}

/** Store one completed anonymous result for the authenticated hand-off.
 * A short-lived result handoff survives email confirmation opening a new tab.
 * Only the formatted result is stored; it expires after 30 minutes.
 */
export function saveAnonymousGrowthResult(result: Omit<GrowthToolResult, 'createdAt'>): boolean {
  try {
    if (hasUsedAnonymousGrowthSession()) return false
    const payload: GrowthToolResult = { ...result, createdAt: Date.now() }
    window.localStorage.setItem(PENDING_RESULT_KEY, JSON.stringify(payload))
    window.localStorage.setItem(ANONYMOUS_ATTEMPT_KEY, '1')
    return true
  } catch {
    return false
  }
}

export function getPendingGrowthResult(now = Date.now()): GrowthToolResult | null {
  try {
    const raw = window.localStorage.getItem(PENDING_RESULT_KEY)
    if (!raw) return null
    const value = JSON.parse(raw) as Partial<GrowthToolResult>
    if (
      typeof value.toolId !== 'string' ||
      typeof value.toolTitle !== 'string' ||
      typeof value.label !== 'string' ||
      typeof value.value !== 'string' ||
      typeof value.note !== 'string' ||
      typeof value.createdAt !== 'number' ||
      now - value.createdAt < 0 ||
      now - value.createdAt > RESULT_TTL_MS
    ) return null
    return value as GrowthToolResult
  } catch {
    return null
  }
}
