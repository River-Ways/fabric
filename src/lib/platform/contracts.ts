export type ContractIssue = { path: string; message: string }
export type ContractResult<T> = { ok: true; value: T } | { ok: false; issues: ContractIssue[] }

export type FieldRule<T> = {
  required?: boolean
  validate?: (value: unknown, input: T) => string | null
}

export function validateObject<T extends Record<string, unknown>>(
  input: unknown,
  rules: Record<keyof T & string, FieldRule<T>>,
): ContractResult<T> {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return { ok: false, issues: [{ path: '', message: 'Expected an object.' }] }
  }
  const value = input as T
  const issues: ContractIssue[] = []
  for (const [path, rule] of Object.entries(rules)) {
    const field = value[path as keyof T]
    if (rule.required && (field === undefined || field === null || field === '')) {
      issues.push({ path, message: 'This field is required.' })
      continue
    }
    if (field !== undefined && field !== null && rule.validate) {
      const message = rule.validate(field, value)
      if (message) issues.push({ path, message })
    }
  }
  return issues.length ? { ok: false, issues } : { ok: true, value }
}

export function requireUuid(value: unknown): string | null {
  return typeof value === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)
    ? null
    : 'Expected a valid UUID.'
}

export function requireNonNegativeNumber(value: unknown): string | null {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? null
    : 'Expected a non-negative number.'
}

export function requireOneOf<T extends string>(values: readonly T[]) {
  return (value: unknown): string | null => values.includes(value as T) ? null : `Expected one of: ${values.join(', ')}.`
}

export function assertContract<T>(result: ContractResult<T>): T {
  if (result.ok) return result.value
  throw new Error(result.issues.map((issue) => `${issue.path}: ${issue.message}`).join('; '))
}
