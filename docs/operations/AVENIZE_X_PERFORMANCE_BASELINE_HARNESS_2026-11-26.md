# Avenize X — performance baseline harness (26–27 November 2026)

## Implementation
- Branch: `feat/avenize-x-performance-baseline-20261126`
- PR: #826, draft; no merge or production deployment.
- Original base: main `4c2f8565e3537491b9212b8e4d92f6a255358579`.
- Current main observed 2026-11-27: `ee853666ec98fde08273db0f83dad35f6829b227`, tree `5e585da392eea10620c3b3d3c2d262a9e3d6702d`. This tree equals the original base tree; the branch graph is two commits behind due to a mainline commit/revert pair. No rebase or history rewrite was performed.
- Performance harness original SHA: `a5ca7498791f728552825f27869b948c66956944`.
- Serverless Chromium selector commit: `ec35cc26fc7ef841db9af91f8c64c46f9bbd05c7`.
- **Correctness-fix code commit:** `bdd9c4845b082d5a810b59831003f08d7ffb0a4b`.
- **Code tree:** `a398f4c3601ee5e822cb4d93765760c95e027dee`.
- Parent of code commit: `ec35cc26fc7ef841db9af91f8c64c46f9bbd05c7`.
- Exact updated source blobs:
  - `scripts/avenize-x/performance-baseline.mjs`: `d066955fca202d1efb2491a62758710dac68e247`
  - `scripts/avenize-x/performance-metrics.mjs`: `7aa3bc0c45caba793ff650c3601b4c3bf03f156e`
  - `scripts/avenize-x/performance-metrics.node.mjs`: `d4109597566460bd50a1139cce9c55afcda9e613`

## Measurements captured
Per public same-origin route, fresh browser context, repeated samples:
- TTFB, DOMContentLoaded, load event, FCP, LCP and wall-clock navigation.
- p50/p95/min/max plus sample counts and raw samples.
- response status, page errors and navigation failures.
- exact Git commit and Git tree from the local checkout at run time.
- browser/OS, viewport, device scale factor, reduced-motion setting and network/CPU methodology.

Default routes: `/`, `/pricing`, `/login`; default 5 samples each. Use `PERF_BASE_URL`, `PERF_PATHS`, `PERF_SAMPLES` and `PERF_PROFILE=mobile-emulated` to configure. The script permits only HTTPS (or localhost), no URL credentials, and same-origin paths. It performs unauthenticated read-only navigations; no form submission or data write.

## 27 November correctness hardening
- Percentile aggregation now accepts only actual finite, non-negative numeric observations. `null`, `undefined`, empty strings, booleans, numeric strings, negative values, NaN and infinities are not coerced into artificial zero/one measurements.
- Navigation success is centralized: only integer HTTP statuses 200–399 without a navigation error count as successful.
- HTTP 4xx/5xx and missing responses now increment the top-level `failed_navigations` count as well as the route failure count. Previously that top-level count only included thrown navigation errors.
- Added regression coverage for invalid measurements and HTTP error statuses.

## Commands and exact local verification
Executed in a local container with Node.js v22.16.0:
- `node --check scripts/avenize-x/performance-baseline.mjs`: exit 0.
- `node --check scripts/avenize-x/performance-metrics.mjs`: exit 0.
- `node --check scripts/avenize-x/performance-metrics.node.mjs`: exit 0.
- `node --test scripts/avenize-x/performance-metrics.node.mjs`: **4/4 passed, 0 failed**.
- The exact test and helper sources were committed as the blobs above; the code commit/tree were returned by GitHub and the branch ref update used an expected-head check.

## Not yet verified
- Browser execution has NOT occurred. `@playwright/test` is not installed in the execution container; system Chromium alone is insufficient for the harness. The branch's `@sparticuz/chromium` path has not been exercised.
- No p50/p95 timing, navigation-speed improvement, route-transition latency, interaction latency, authenticated data freshness, physical-device result or low-end-device result is claimed.
- The earlier Cloudflare Preview build `7b415400-5a9c-4a90-bacb-a320262de0a4` succeeded on older head `76ca9ad6e32d71c67f93b683cce94e0a5387ff84`; it is **not** evidence for the current branch head.
- GitHub Actions jobs for the current candidate must be inspected at their exact head; the prior runner-allocation failures with empty steps are not test results.

## Release/72-hour limitation
This is a repeatable measurement instrument, not the baseline result itself. Exact browser timings and before/after comparison still require an approved functioning browser runtime. Mobile profile is emulated and is not a physical low-end device; the default does not throttle network or CPU. This report must not be used to claim global p50/p95 performance.
