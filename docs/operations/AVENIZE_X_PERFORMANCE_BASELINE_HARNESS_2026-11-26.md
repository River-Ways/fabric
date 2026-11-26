# Avenize X — performance baseline harness (26 November 2026)

## Implementation
- Branch: `feat/avenize-x-performance-baseline-20261126`
- Base: main `4c2f8565e3537491b9212b8e4d92f6a255358579`
- Files:
  - `scripts/avenize-x/performance-baseline.mjs`
  - `scripts/avenize-x/performance-metrics.mjs`
  - `scripts/avenize-x/performance-metrics.node.mjs`
  - `package.json` (adds `perf:baseline` and `perf:test`)
- Baseline harness SHA at implementation: `a5ca7498791f728552825f27869b948c66956944`
- Package script commit: `2b808b7339b44a652aee8a38539f25613637ac28`
- The exact tree SHA is not exposed by the connected GitHub commit metadata. No tree value is inferred.

## Measurements captured
Per public same-origin route, fresh browser context, repeated samples:
- TTFB, DOMContentLoaded, load event, FCP, LCP and wall-clock navigation.
- p50/p95/min/max plus sample counts and raw samples.
- response status, page errors and navigation failures.
- exact Git commit and Git tree from the local checkout at run time.
- browser/OS, viewport, device scale factor, reduced-motion setting and network/CPU methodology.

Default routes: `/`, `/pricing`, `/login`; default 5 samples each. Use `PERF_BASE_URL`, `PERF_PATHS`, `PERF_SAMPLES` and `PERF_PROFILE=mobile-emulated` to configure. The script permits only HTTPS (or localhost), no URL credentials, and same-origin paths. It performs unauthenticated read-only navigations; no form submission or data write.

## Commands and exact source verification
- `node --check scripts/avenize-x/performance-baseline.mjs`: exit 0.
- `node --check scripts/avenize-x/performance-metrics.mjs`: exit 0.
- `node --check scripts/avenize-x/performance-metrics.node.mjs`: exit 0.
- `node --test scripts/avenize-x/performance-metrics.node.mjs`: 3/3 passed, 0 failed.
- Local Git blob hashes matched the exact GitHub blob SHAs for the baseline script, metrics helper and Node test.
- `package.json` fetched from the exact branch parsed as valid JSON and contains both scripts.
- Full browser execution has NOT occurred. Playwright package/browser are absent in this local execution container; the TinyFish browser run was not started because the connected wallet balance is negative. No performance measurements are claimed.

## Release/72-hour limitation
This is a repeatable measurement instrument, not the baseline result itself. Exact device, network, browser timings and before/after comparison still require an approved functioning browser runtime. Mobile profile is emulated and is not a physical low-end device; the default does not throttle network or CPU. This report must not be used to claim global p50/p95 performance.
