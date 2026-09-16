const STORAGE_PREFIX = 'avenize:idempotency:'

export type IdempotencyRecord = {
  key: string
  operation: string
  createdAt: number
}

export function createIdempotencyKey(operation: string, seed = crypto.randomUUID()): string {
  return `${operation}:${seed}`
}

export function rememberIdempotencyKey(operation: string, key: string): IdempotencyRecord {
  const record = { key, operation, createdAt: Date.now() }
  try {
    sessionStorage.setItem(`${STORAGE_PREFIX}${operation}`, JSON.stringify(record))
  } catch {
    // Storage is an optimisation; server-side uniqueness remains authoritative.
  }
  return record
}

export function getRecentIdempotencyKey(operation: string, maxAgeMs = 15 * 60_000): string | null {
  try {
    const raw = sessionStorage.getItem(`${STORAGE_PREFIX}${operation}`)
    if (!raw) return null
    const record = JSON.parse(raw) as IdempotencyRecord
    if (Date.now() - record.createdAt > maxAgeMs) return null
    return record.key
  } catch {
    return null
  }
}

export async function runIdempotently<T>(
  operation: string,
  action: (idempotencyKey: string) => Promise<T>,
): Promise<T> {
  const key = createIdempotencyKey(operation)
  rememberIdempotencyKey(operation, key)
  return action(key)
}
