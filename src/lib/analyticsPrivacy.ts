export function buildSearchAnalyticsMetadata(query: string, resultsCount?: number): Record<string, number> {
  return {
    queryLength: query.length,
    ...(Number.isFinite(resultsCount) ? { resultsCount: resultsCount as number } : {}),
  }
}

export function buildErrorAnalyticsMetadata(error: Error | string): { errorType: string } {
  const allowed = new Set(['Error', 'TypeError', 'RangeError', 'ReferenceError', 'SyntaxError', 'NetworkError', 'AbortError'])
  const name = typeof error === 'string' ? 'Error' : error.name
  return { errorType: allowed.has(name) ? name : 'Error' }
}
