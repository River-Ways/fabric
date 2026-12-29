# GitHub Actions zero-cost recovery

**Incident:** private-repository GitHub-hosted runners stopped allocating after the included Actions allowance was exhausted.

## Root cause (evidence, not inference)

See `CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md`. The account's included allowance reached 2,000/2,000 minutes while the spending limit was $0. Jobs then showed `runner_id=0` and zero steps. A job with zero steps never ran the repository's code, so its red conclusion is not a test result.

The repository-side mitigations already landed:
- Duplicate `free-ci-proof.yml` and `runner-smoke.yml` workflows are manual-only; the Free CI Proof targets the previously registered Windows runner.
- Scheduled production/control-plane backstops were reduced to avoid unnecessary runner burn.
- The schedule burn-budget guard remains enabled.
- Canonical CI, security, UX, and deployment gates have not been marked passed or weakened.

## PostgreSQL capability discovery on the existing Windows runner

The canonical `database-tests` job is not merely a migration syntax check: it starts a disposable PostgreSQL 15 service, applies the Supabase compatibility shim, replays the complete migration chain on a fresh database, and executes schema, cross-tenant RLS, payment, trigger and multi-user journey SQL assertions. The Windows certification must not claim this coverage.

A read-only manual probe, `.github/workflows/free-postgres-capability-probe.yml`, now checks the existing runner for:
- Docker CLI and daemon availability/context;
- an existing `psql` client and version;
- installed PostgreSQL Windows services and their status;
- an existing listener on TCP 5432.

The probe does not install software, start services, pull images, create containers, connect to a database, or alter data. Run **Avenize Free PostgreSQL Capability Probe** on the trusted recovery branch before choosing an execution strategy. Retain its artifact as evidence. Based on those results, implement the least-invasive zero-cost route; do not assume Docker or PostgreSQL is installed and do not install either on the owner's machine without approval.

## What repository changes cannot do

Repository changes cannot restore GitHub-hosted minutes before the allowance resets, change account billing, or register a runner. Do not increase the spending limit or purchase an upgrade for this recovery. The intended path is $0 spend.

## Existing self-hosted runner — revalidate, do not re-register

Historical repository evidence confirms that the owner already completed registration:
- Closed PR #535 records that on 2026-10-19 the registered runner `avenize-windows-free`, runner ID **21**, advertised all four required labels: `self-hosted`, `Windows`, `X64`, and `avenize-free`.
- The same record confirms that a certification job was allocated to runner ID 21. The label-mismatch fix was closed as superseded because the runner already had the correct labels.

That is proof of successful registration and allocation at that time. It is not proof that the machine is online today. Do not repeat registration unless the repository's current Runners page actually shows the runner is absent or offline for a sustained reason.

The correct next step is a controlled revalidation:
1. Open **Repository → Settings → Actions → Runners** and check whether `avenize-windows-free` is online. Do not create a duplicate runner.
2. Open **Actions → Avenize Free CI Proof**, select branch `recovery/windows-self-hosted-free-ci-proof-20261229`, and run the manual workflow. It targets the existing four-label Windows runner and runs locked dependency installation, typecheck and unit tests without consuming hosted minutes.
3. If the run queues, inspect the runner's online state and exact labels. If it starts, retain the run ID, runner ID/name, executed steps and final result as evidence. Do not infer a code failure from a job that never allocated.
4. After the compact proof passes, run **Avenize Free Self-Hosted Certification** on the same trusted branch. It adds the agent-harness and payment-entrypoint audit, Python security/manifest tests, schema-drift, session-lifecycle, design and UI constitution checks, UI contract, Deno edge-function type checks and shared tests, all nine canonical browser UX suites (Chromium and WebKit), the critical user-journey Playwright E2E suite, anti-slop and design-skill-stack gates to lint, typecheck, unit tests, localization and production build.

Both manual jobs now have a job-level guard requiring the exact reviewed branch `recovery/windows-self-hosted-free-ci-proof-20261229`; dispatching either workflow against another ref skips the job. The Windows certification's terminal message is explicitly scoped to source/test certification and lists PostgreSQL migration/RLS replay, production deployment, live provider transactions and independent release certification as excluded gates. Never paste runner registration tokens into ChatGPT, tickets, source code or logs. Do not allow untrusted pull-request or fork code to execute on the owner-controlled machine.

## What the certification actually proves

The expanded workflow runs:
- locked dependency installation (`npm ci`);
- TypeScript typecheck, lint, unit tests, agent-harness contract and payment-entrypoint audit;
- Python security/manifest regression tests;
- schema drift, session lifecycle, design constitution and UI constitution checks;
- UI contract, Deno type checks for every Supabase Edge Function entrypoint, shared Edge Function tests, all nine canonical browser UX suites (Chromium and WebKit), anti-slop and design skill-stack gates;
- localization catalog and formatting gates;
- production build, including the build-time security checks.

This is broader zero-cost source/test evidence on the owner-controlled Windows runner. It does **not** certify PostgreSQL migration replay or runtime RLS, because the canonical migration job depends on a Linux PostgreSQL service container. It also does not certify live Cloudflare routing, deployment promotion, or the real payment lifecycle. Those require separate execution and evidence. Do not merge or promote solely because this runner workflow passes.

## Verification and closure criteria

- [ ] The runner appears online in repository settings with the `avenize-free` label.
- [ ] The manual Free CI Proof completes with positive runner allocation and executed steps.
- [ ] The expanded manual certification completes with all listed gates passing.
- [ ] Canonical Linux database/RLS, Edge Function, UX and integration gates have separately passed or have explicit, justified blockers.
- [ ] No gate is treated as passed because it was skipped, queued, or had zero steps.
- [ ] Actions usage and the schedule burn-budget guard are rechecked after recovery.
- [ ] Production is independently verified after any separately approved deployment.

Until the runner is online and the manual workflows have actually passed, the incident is root-caused and usage-mitigated, but execution recovery remains open. A workflow change alone cannot close this infrastructure blocker.

## Manual runner smoke test — no hosted fallback

`.github/workflows/runner-smoke.yml` is also manual-only and now targets the existing `[self-hosted, Windows, X64, avenize-free]` runner. Its job is guarded to the reviewed recovery branch. It performs locked dependency installation, Node syntax checks and required-file checks only; it does not invoke production actions. Do not restore a GitHub-hosted fallback for this diagnostic workflow. A skipped job on another branch is intentional.
