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
