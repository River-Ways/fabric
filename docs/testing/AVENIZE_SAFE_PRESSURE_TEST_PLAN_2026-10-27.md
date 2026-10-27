# Avenize Safe Pressure-Test Plan

**Date:** 2026-10-27  
**Status:** Plan only; no load test executed  
**Release state:** NO-GO  
**Safety rule:** Do not load-test production or write to production data without a separately approved, scoped run.

## Recommendation

Use the existing `akinsify00511-cpu/fabric` repository as the test harness. It already includes:
- k6 at `tests/performance/production-smoke.js` and `.github/workflows/performance-certification.yml`
- Playwright browser certification at `.github/workflows/production-browser-certification.yml`
- E2E coverage under `tests/e2e/` and production journey scripts

Do not add another testing repository before using these assets. If the existing k6 scenario proves too narrow, use the open-source Grafana k6 project as the load-generation engine and keep Avenize-specific scenarios in this repo.

## Critical limitation in current k6 scenario

The existing `production-smoke.js` performs a single GET against the configured target (default `https://avenize.com`), defaults to 5 virtual users for 30 seconds, and checks only HTTP status and response duration (p95 < 3 seconds, failure rate < 5%). It is a lightweight marketing-page smoke test, not an application capacity test. It does not exercise authenticated routes, Supabase RPC/database operations, tenant isolation, writes, payments, or concurrent business workflows.

## Phase 0 — prepare without traffic

1. Pin the exact candidate commit SHA and identify the deployed frontend/backend versions.
2. Inspect the current k6 script and workflow on that exact SHA; do not assume `main` or a named branch equals production.
3. Confirm the approved non-production base URL, database, edge-function environment, test tenant, and cleanup method.
4. Confirm test data is synthetic and isolated. Do not use production customer records.
5. Capture baseline metrics: response time p50/p95/p99, HTTP errors, throughput, browser console errors, Supabase/API latency, database CPU/connections/locks, edge-function errors, and resource saturation.
6. Establish abort thresholds and one operator responsible for stopping the run.

## Phase 1 — safe local / staging baseline

Run a browser journey at low concurrency first:
- login with a dedicated test account
- load dashboard and business context
- open CRM list and detail pages
- create/update a synthetic lead, verify persistence, then clean up
- open project/people/finance read-only screens
- verify unauthorized and cross-tenant access is denied using dedicated fixtures

Then run k6 against staging only:
- warm-up: 1–2 VUs for 1 minute
- baseline: 5 VUs for 3 minutes
- step load: 10, 20, 40 VUs, 3 minutes per step, only if earlier step is healthy
- stop immediately on sustained 5xx, unexpected writes, elevated database errors, high lock wait, or service saturation

The values above are a proposed staging schedule, not a claim that Avenize can sustain that load. Confirm the staging environment's capacity and owner approval before execution.

## Phase 2 — realistic workload model

Create separate k6 scenarios instead of hitting only the homepage:
- public marketing/pricing routes (read-only)
- authenticated dashboard and business-context reads
- CRM list/detail and search
- project and people reads
- write scenario using synthetic records only, with idempotency and cleanup
- edge-function calls only when safe test contracts and dedicated test credentials exist

Do not use k6 to automate real payment charges, email blasts, SMS, or destructive production writes. Use provider sandbox/test modes for payment tests.

## Measurement and pass/fail

Before a run, the owner must set thresholds appropriate to the staging shape. At minimum report:
- requests/second and completed iterations
- p50/p95/p99 latency per route or operation
- error rate by status and failure class
- database connection saturation, CPU, slow queries, lock waits, pool exhaustion
- edge-function latency, timeout, and error counts
- frontend browser errors and failed API requests
- test environment, commit SHA, test-data scope, run time, and exact command/config

A passing homepage smoke does not equal passing capacity certification. A staging pass does not prove production capacity unless production topology and data shape are comparable and documented.

## Production boundary

No production load test is authorized by this plan. A production run requires explicit owner approval for target URL, maximum VUs, duration, allowed routes, rate limits, test window, abort thresholds, and monitoring operator. Start with a low-rate read-only canary; do not run a ramping load test against production by default.

## Known execution constraint

The repository has a hosted GitHub Actions performance workflow, but current project context says private-repository hosted runner minutes were exhausted and the self-hosted runner was not confirmed available. Therefore, do not report a workflow as executed until a run ID and artifact exist. Prefer an existing authorized local/staging runner or wait for the already-approved free self-hosted runner; do not enable paid runners or change billing without approval.
