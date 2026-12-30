export type BoundedQueryIntegerResult =
  | { ok: true; value: number }
  | { ok: false; error: string }

/**
 * Parse a single decimal integer query parameter with an inclusive range.
 * Missing values use the endpoint's explicit default; duplicates, signs,
 * decimals, exponent notation, whitespace and out-of-range values are rejected.
 */
export function parseSingleBoundedIntegerQueryParam(
  url: URL,
  key: string,
  defaultValue: number,
  min: number,
  max: number,
): BoundedQueryIntegerResult {
  if (
    !key ||
    !Number.isSafeInteger(defaultValue) ||
    !Number.isSafeInteger(min) ||
    !Number.isSafeInteger(max) ||
    min > max ||
    defaultValue < min ||
    defaultValue > max
  ) {
    return { ok: false, error: 'Invalid query validation configuration' }
  }

  const values = url.searchParams.getAll(key)
  if (values.length === 0) return { ok: true, value: defaultValue }
  if (values.length !== 1) return { ok: false, error: `${key} must appear once` }

  const raw = values[0]
  if (!/^(?:0|[1-9]\d*)$/.test(raw)) {
    return { ok: false, error: `${key} must be a decimal integer between ${min} and ${max}` }
  }

  const value = Number(raw)
  if (!Number.isSafeInteger(value) || value < min || value > max) {
    return { ok: false, error: `${key} must be a decimal integer between ${min} and ${max}` }
  }

  return { ok: true, value }
}
