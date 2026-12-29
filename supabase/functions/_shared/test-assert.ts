import { deepStrictEqual, ok } from 'node:assert/strict'

/** Local assertion helpers keep edge-function tests independent of mutable remote test modules. */
export const assert = ok
export const assertEquals = deepStrictEqual

export function assertStringIncludes(actual: string, expected: string, message?: string): void {
  ok(actual.includes(expected), message ?? `Expected string to include: ${expected}`)
}
