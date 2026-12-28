/**
 * Supabase resolves query errors as result objects; Promise.all alone does not
 * reject. Keep source labels aligned with the dashboard's conditional queries
 * and fail closed rather than presenting an errored source as a real zero.
 */
export function getDashboardQueryFailures(
  results: Array<{ data?: unknown; error?: unknown }>,
  sourceLabels: string[],
): string[] {
  return results.flatMap((result, index) => result?.error ? [sourceLabels[index] ?? `source ${index + 1}`] : [])
}
