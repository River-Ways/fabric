/**
 * Client-side preflight for scoped exports.
 * This does not replace data_exports RLS or server-side authorization.
 */
export function isScopedExportAuthorized(data: unknown, error: unknown): boolean {
  return error == null && data === true
}
