export type DashboardModule = 'finance' | 'crm' | 'inventory' | 'projects'

/**
 * Preserve the relationship between each conditional query and its result.
 * Never destructure a conditional Promise.all array by fixed position.
 */
export function indexDashboardQueryResults<T>(
  results: T[],
  sourceLabels: string[],
): Record<string, T | undefined> {
  return Object.fromEntries(sourceLabels.map((label, index) => [label, results[index]]))
}

/**
 * Supabase resolves query errors as result objects; Promise.all alone does not
 * reject. Core attention sources are handled separately from optional modules.
 */
export function getDashboardQueryFailures(
  results: Array<{ data?: unknown; error?: unknown }>,
  sourceLabels: string[],
): string[] {
  return results.flatMap((result, index) => result?.error ? [sourceLabels[index] ?? `source ${index + 1}`] : [])
}

/** Collapse individual failed queries into the module whose figures depend on them. */
export function getDashboardUnavailableModules(failedSources: string[]): DashboardModule[] {
  const failed = new Set(failedSources)
  const unavailable: DashboardModule[] = []
  if (failed.has('finance')) unavailable.push('finance')
  if (['CRM deals', 'leads', 'requests', 'quotes', 'orders'].some(source => failed.has(source))) unavailable.push('crm')
  if (failed.has('inventory')) unavailable.push('inventory')
  if (failed.has('projects')) unavailable.push('projects')
  return unavailable
}

export interface DashboardTask {
  id?: string | number
  title?: string
  due_date?: string | null
  priority?: string | null
  created_at?: string | null
  [key: string]: unknown
}

/** Prioritize overdue and near-term work without hiding undated tasks. */
export function sortDashboardTasks<T extends DashboardTask>(tasks: T[], now: Date = new Date()): T[] {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
  const tomorrow = today + 24 * 60 * 60 * 1000
  const nextWeek = today + 7 * 24 * 60 * 60 * 1000
  const dueTime = (value?: string | null): number | null => {
    if (!value) return null
    const dateOnly = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value)
    const parsed = dateOnly
      ? new Date(Number(dateOnly[1]), Number(dateOnly[2]) - 1, Number(dateOnly[3]))
      : new Date(value)
    return Number.isNaN(parsed.getTime()) ? null : parsed.getTime()
  }
  const bucket = (value?: string | null): number => {
    const due = dueTime(value)
    if (due === null) return 4
    if (due < today) return 0
    if (due < tomorrow) return 1
    if (due < nextWeek) return 2
    return 3
  }
  const priority = (value?: string | null): number => {
    const normalized = (value || '').toLowerCase()
    if (normalized === 'urgent' || normalized === 'critical') return 0
    if (normalized === 'high') return 1
    if (normalized === 'medium' || normalized === 'normal') return 2
    if (normalized === 'low') return 3
    return 4
  }
  return [...tasks].sort((a, b) => {
    const urgencyDifference = bucket(a.due_date) - bucket(b.due_date)
    if (urgencyDifference) return urgencyDifference
    const priorityDifference = priority(a.priority) - priority(b.priority)
    if (priorityDifference) return priorityDifference
    return (dueTime(a.due_date) ?? Number.MAX_SAFE_INTEGER) - (dueTime(b.due_date) ?? Number.MAX_SAFE_INTEGER)
  })
}
