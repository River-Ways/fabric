import test from "node:test";
import assert from "node:assert/strict";
import {percentile, summarize, isSuccessfulNavigation, summarizeSuccessfulMeasurements, paintMetric} from "./performance-metrics.mjs";

test("captures first-contentful-paint and largest-contentful-paint from buffered entries or observer fallback", () => {
  const paint = [{name:"first-contentful-paint",startTime:123.4,entryType:"paint"}];
  assert.equal(paintMetric(paint,"first-contentful-paint"),123.4);
  assert.equal(paintMetric(paint,"largest-contentful-paint",456.7),456.7);
  assert.equal(paintMetric([], "first-contentful-paint", null),null);
  assert.equal(paintMetric([{name:"first-contentful-paint",startTime:-1}], "first-contentful-paint", 0),0);
});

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

test("summarizes only successful navigation samples, excluding HTTP failures and timeouts", () => {
  const rows = [{status:200,error:null,ttfb_ms:100},{status:503,error:null,ttfb_ms:900},{status:200,error:null,ttfb_ms:200},{status:404,error:null,ttfb_ms:500},{status:null,error:"TimeoutError",ttfb_ms:700}];
  assert.deepEqual(summarizeSuccessfulMeasurements(rows,"ttfb_ms"),{samples:2,p50_ms:150,p95_ms:195,min_ms:100,max_ms:200});
});
test("returns an empty summary when a route has no successful samples", () => {
  assert.deepEqual(summarizeSuccessfulMeasurements([{status:500,error:null,lcp_ms:40}],"lcp_ms"),{samples:0,p50_ms:null,p95_ms:null,min_ms:null,max_ms:null});
});
