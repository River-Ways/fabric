import { deepStrictEqual, ok } from "node:assert/strict";

export function assert(condition: unknown, message?: string): asserts condition {
  ok(condition, message ?? "Assertion failed");
}

export function assertEquals(actual: unknown, expected: unknown, message?: string): void {
  deepStrictEqual(actual, expected, message ?? "Values are not deeply equal");
}

export function assertStringIncludes(actual: string, expected: string, message?: string): void {
  assert(
    actual.includes(expected),
    message ?? `Expected string to include ${JSON.stringify(expected)}, received ${JSON.stringify(actual)}`,
  );
}
