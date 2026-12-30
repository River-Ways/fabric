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
    if (
      !result.toolId || result.toolId.length > 64 ||
      !result.toolTitle || result.toolTitle.length > 100 ||
      !result.label || result.label.length > 100 ||
      !result.value || result.value.length > 100 ||
      typeof result.note !== 'string' || result.note.length > 500
    ) return false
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
    const valid =
      typeof value.toolId === 'string' && value.toolId.length > 0 && value.toolId.length <= 64 &&
      typeof value.toolTitle === 'string' && value.toolTitle.length > 0 && value.toolTitle.length <= 100 &&
      typeof value.label === 'string' && value.label.length > 0 && value.label.length <= 100 &&
      typeof value.value === 'string' && value.value.length > 0 && value.value.length <= 100 &&
      typeof value.note === 'string' && value.note.length <= 500 &&
      typeof value.createdAt === 'number' &&
      now - value.createdAt >= 0 &&
      now - value.createdAt <= RESULT_TTL_MS
    if (!valid) {
      window.localStorage.removeItem(PENDING_RESULT_KEY)
      return null
    }
    return value as GrowthToolResult
  } catch {
    try { window.localStorage.removeItem(PENDING_RESULT_KEY) } catch { /* storage unavailable */ }
    return null
  }
}
