import test from "node:test";
import assert from "node:assert/strict";
import {percentile, summarize, isSuccessfulNavigation, isAllowedMainFrameNavigation} from "./performance-metrics.mjs";

test("computes interpolated p50 and p95 from unordered samples", () => {
  assert.equal(percentile([100, 0, 50, 150], 0.5), 75);
  assert.deepEqual(summarize([100, 0, 50, 150]), {samples: 4, p50_ms: 75, p95_ms: 142.5, min_ms: 0, max_ms: 150});
});

test("ignores absent, non-numeric and negative measurements without coercing them to zero", () => {
  assert.deepEqual(summarize([10, NaN, -2, Infinity, null, undefined, "", "20", true]), {samples: 1, p50_ms: 10, p95_ms: 10, min_ms: 10, max_ms: 10});
  assert.deepEqual(summarize([NaN, -1, null, "12", false]), {samples: 0, p50_ms: null, p95_ms: null, min_ms: null, max_ms: null});
  assert.throws(() => percentile([null, undefined, "", false], 0.5), TypeError);
});

test("rejects invalid percentile requests and empty input", () => {
  assert.throws(() => percentile([], 0.5), TypeError);
  assert.throws(() => percentile([1], 1.2), RangeError);
});

test("classifies HTTP error responses and failed navigations as failures", () => {
  assert.equal(isSuccessfulNavigation(200), true);
  assert.equal(isSuccessfulNavigation(302), true);
  assert.equal(isSuccessfulNavigation(204), true);
  for (const status of [null, 0, 199, 400, 404, 500]) {
    assert.equal(isSuccessfulNavigation(status), false, `status ${status} must fail`);
  }
  assert.equal(isSuccessfulNavigation(200, "TimeoutError"), false);
});

test("allows only same-origin main-frame redirects in the read-only benchmark", () => {
  const origin = "https://avenize.com";
  assert.equal(isAllowedMainFrameNavigation("https://avenize.com/login", origin), true);
  assert.equal(isAllowedMainFrameNavigation("https://avenize.com:443/path", origin), true);
  for (const url of ["https://evil.example/", "http://avenize.com/", "javascript:alert(1)", "not a URL", "", null]) {
    assert.equal(isAllowedMainFrameNavigation(url, origin), false, `must reject ${String(url)}`);
  }
});
