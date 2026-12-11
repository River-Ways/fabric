/** Convert transport-level Supabase Auth failures into actionable user-facing copy. */
export function getAuthErrorMessage(
  error: unknown,
  fallback: string,
  networkMessage: string,
): string {
  const candidate = error && typeof error === 'object' ? error as { name?: unknown; message?: unknown } : {}
  const name = typeof candidate.name === 'string' ? candidate.name : ''
  const message = typeof candidate.message === 'string' ? candidate.message : ''
  if (name === 'AuthRetryableFetchError' || /network|fetch|load failed|timeout|connection/i.test(message)) {
    return networkMessage
  }
  return message || fallback
}
