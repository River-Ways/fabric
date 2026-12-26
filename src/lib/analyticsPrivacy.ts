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

const BLOCKED_METADATA_KEY = /password|token|secret|email|phone|address|birth|medical|health|bank|account|card|ssn|nin|tax|salary|payroll|message|content|query|stack|note|notes|description|name|cookie|authorization|userid|staffid|customerid|businessid|ipaddress|errormessage|errorstack/i
const EMAIL_VALUE = /\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i

function sanitizeValue(value: unknown, depth = 0): unknown {
  if (value === null || typeof value === 'boolean') return value
  if (typeof value === 'number') return Number.isFinite(value) ? value : undefined
  if (typeof value === 'string') {
    if (value.length > 256 || EMAIL_VALUE.test(value)) return undefined
    return value
  }
  if (Array.isArray(value)) {
    if (depth >= 4) return undefined
    return value.slice(0, 50).map(item => sanitizeValue(item, depth + 1)).filter(item => item !== undefined)
  }
  if (typeof value === 'object') {
    if (depth >= 4) return undefined
    const safe: Record<string, unknown> = {}
    for (const [key, child] of Object.entries(value as Record<string, unknown>)) {
      const normalizedKey = key.toLowerCase().replace(/[^a-z0-9]/g, '')
      if (normalizedKey !== 'querylength' && BLOCKED_METADATA_KEY.test(normalizedKey)) continue
      const cleaned = sanitizeValue(child, depth + 1)
      if (cleaned !== undefined) safe[key] = cleaned
    }
    return safe
  }
  return undefined
}

export function sanitizeAnalyticsMetadata(input?: Record<string, unknown> | null): Record<string, unknown> {
  const value = sanitizeValue(input ?? {})
  return value && typeof value === 'object' && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {}
}
