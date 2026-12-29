import { deepStrictEqual, ok } from 'node:assert/strict'

/** Local assertion helpers keep edge-function tests independent of mutable remote test modules. */
/**
 * Keep the assertion signature explicit at this module boundary. Deno's
 * TypeScript checker rejects re-exported assertion-function aliases with
 * TS2775 at call sites, even when the alias is annotated as typeof ok.
 */
export function assert(condition: unknown, message?: string): asserts condition {
  ok(condition, message)
}

/**
 * Equality is a test assertion, not a type-narrowing API. A normal function
 * declaration avoids TS2775 for consumers while preserving strict equality
 * semantics and Node's assertion diagnostics.
 */
export function assertEquals(actual: unknown, expected: unknown, message?: string): void {
  if (message === undefined) {
    deepStrictEqual(actual, expected)
  } else {
    deepStrictEqual(actual, expected, message)
  }
}

export function assertStringIncludes(actual: string, expected: string, message?: string): void {
  ok(actual.includes(expected), message ?? \`Expected string to include: \${expected}\`)
}
