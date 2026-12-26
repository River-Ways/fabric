export function buildSearchAnalyticsMetadata(query: string, resultsCount?: number): Record<string, number> {
  return {
    queryLength: query.length,
    ...(Number.isFinite(resultsCount) ? { resultsCount: resultsCount as number } : {}),
  }
}

export function buildErrorAnalyticsMetadata(error: Error | string): { errorType: string } {
  return { errorType: typeof error === 'string' ? 'Error' : (error.name || 'Error') }
}
