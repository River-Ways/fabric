import test from "node:test";
import assert from "node:assert/strict";
import {percentile, summarize} from "./performance-metrics.mjs";

test("computes interpolated p50 and p95 from unordered samples", () => {
  assert.equal(percentile([100, 0, 50, 150], 0.5), 75);
  assert.deepEqual(summarize([100, 0, 50, 150]), {samples: 4, p50_ms: 75, p95_ms: 142.5, min_ms: 0, max_ms: 150});
});

test("ignores invalid and negative measurements but reports empty metrics explicitly", () => {
  assert.deepEqual(summarize([10, NaN, -2, Infinity]), {samples: 1, p50_ms: 10, p95_ms: 10, min_ms: 10, max_ms: 10});
  assert.deepEqual(summarize([NaN, -1]), {samples: 0, p50_ms: null, p95_ms: null, min_ms: null, max_ms: null});
  assert.deepEqual(summarize([null, undefined, ""]), {samples: 0, p50_ms: null, p95_ms: null, min_ms: null, max_ms: null});
  assert.deepEqual(summarize([null, 12, undefined]), {samples: 1, p50_ms: 12, p95_ms: 12, min_ms: 12, max_ms: 12});
});

test("rejects invalid percentile requests and empty input", () => {
  assert.throws(() => percentile([], 0.5), TypeError);
  assert.throws(() => percentile([1], 1.2), RangeError);
});
