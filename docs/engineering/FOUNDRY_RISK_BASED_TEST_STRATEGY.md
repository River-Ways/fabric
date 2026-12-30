# Avenize Foundry Risk-Based Test Strategy

**Workstream:** FND-005  
**Status:** Initial test map implemented; exact-head validation and independent review pending  
**Source baseline inspected:** `integration/avenize-master-workstream-20261228`

## Purpose

Choose tests from the actual behavior and risk of a change. Do not run a superficial universal checklist and call it certification. Reuse existing Avenize tests and CI jobs; introduce a new test or gate only when a concrete uncovered risk is demonstrated.

## 1. Risk classification

| Class | Typical change | Minimum evidence |
|---|---|---|
| R0 — Documentation only | Docs, comments, templates with no executable/config impact | Markdown/format validation where available; diff and link review |
| R1 — Local deterministic | Pure logic, formatting, isolated UI component | Targeted unit test, typecheck/lint as applicable, regression test |
| R2 — User journey / UI | Routes, forms, navigation, module gates, responsive states | Unit/contract plus relevant browser journey, accessibility/keyboard/responsive checks |
| R3 — Cross-module / integration | Shared API/RPC, events, jobs, entitlement, provider adapter | Contract and integration tests, idempotency/failure paths, affected module journeys |
| R4 — Security / tenant boundary | Auth, roles, RLS, platform admin, secrets, public RPC | Positive and negative authorization tests, cross-tenant isolation, least-privilege and abuse controls; independent security review |
| R5 — Data / payment / irreversible | Migrations, money movement, billing, deletion, external writes | Isolated migration rehearsal, atomicity/idempotency/rollback or forward recovery, provider sandbox proof, independent validation; production approval remains separate |

Classify by the highest credible risk in the change, not by the apparent size of the diff. A one-line RLS or payment change can be R4/R5.

## 2. Existing automated controls to reuse

| Concern | Existing command / workflow | What it establishes | Limitation |
|---|---|---|---|
| Type safety | `npm run typecheck` / CI `Type Check` | TypeScript project build | Does not prove runtime behavior |
| Static quality | `npm run lint` / CI `Lint` | Oxlint findings | Does not prove business correctness |
| Unit behavior | `npm run test:unit` / CI `Unit Tests` | Vitest assertions and coverage artifact | Coverage is not proof of critical-path completeness |
| UI contracts | `npm run test:ui-contract` / CI `UI Contract` | Protected interface/contract assertions | Does not replace browser testing |
| Browser user journeys | `npm run test:e2e` / CI `E2E Tests (Playwright)` | Automated end-to-end flows | Test environment/data must be verified safe |
| UX/accessibility | `npm run test:ux`; CI `UX Gate`, `UI/UX Constitution` | Browser UX/accessibility checks and constitutional checks | Select relevant tests; visual snapshots alone are not sufficient |
| Localization | `npm run avenize:localization:gate`, `npm run avenize:localization:format-gate` | Catalog completeness and canonical formatting | Does not validate translated meaning without review |
| Schema contracts | `python3 scripts/check_schema_drift.py`; Schema Drift workflow | Frontend/schema references and generated contract integrity | Does not prove all runtime DB behavior |
| Migration application | `npm run verify:migrations`; CI `Migrations Apply Clean` and Schema Drift `migration-test` | Applies migration chain to isolated Postgres and checks schema | Clean apply is not production drift reconciliation |
| RLS / tenant isolation | SQL suites in `tests/database` under `Migrations Apply Clean` | Database-level authorization regressions | Must cover affected table/RPC/role paths |
| Governance / security | `npm run avenize:governance:check`, `:contracts`, `:security`; CI Agent Harness, Python Security, governance and payment audit jobs | Deterministic governance and security invariants | Inspect report freshness and exact candidate commit |
| Edge functions | `bash scripts/check_edge_functions.sh`; CI `Edge Functions Type Check` | Deno type-checks edge functions | Does not prove provider runtime configuration |
| Build artifact | `npm run build`; CI `Build` | Production bundle compiles | Does not prove deploy environment or live behavior |
| Deploy environment | `npm run verify:deploy-env` and `npm run verify:vercel-build` | Required public build variables and artifact integrity | Preview isolation additionally requires distinct project refs |
| Production auth funnel | `npm run test:production:auth`; manual-only production browser certification workflow | Explicit production auth/funnel proof | Live, side-effect-sensitive; run only under approved operational conditions |
| Production payment | `npm run test:production:payment` | Provider/payment proof workflow | Never use real customer funds for routine tests |

The canonical CI workflow is read-only at repository permission level. The production deployment workflow is manual-only, requires explicit `PROMOTE` confirmation, and restricts promotion to `main`. Production browser certification is manual-only. These are safety boundaries, not substitutes for change-specific validation.

## 3. Change-to-test selection

| Change touches | Required selection |
|---|---|
| Text, docs, templates | R0 review; verify links and no executable/config side effects |
| Pure function / calculation | R1 targeted unit + boundary cases + typecheck |
| Form / route / component | R1 + R2 relevant browser test, error/empty/loading/permission states, accessibility |
| Module access / navigation | R2 browser journey + role/module positive and negative controls |
| API / RPC / edge function | R3 contract + integration + invalid-input, unauthorized and failure behavior |
| Events / background jobs | R3 duplicate delivery, retry, ordering, idempotency and dead-letter/recovery cases |
| Database schema / migration | R5 isolated clean apply + upgrade path + affected runtime writes + schema/contract + RLS tests |
| Auth / role / platform admin | R4 cross-tenant and cross-role negative controls; platform-admin separation; server-side authorization |
| Payment / billing | R5 atomicity, idempotency, replay, signature rejection, currency/amount boundaries, failure recovery and sandbox proof |
| External email / messaging / provider | R3 provider sandbox or mock, retry/idempotency, opt-out and recipient-scope checks |
| SEO / static routing | Canonical metadata, sitemap, robots, static route response, no SPA fallback for unknown static path, rendered page tests |
| Performance / bundle | Build + bundle analysis + before/after baseline under comparable conditions |
| Dependency / platform upgrade | Full typecheck, lint, unit, build and affected integration/E2E tests; inspect lockfile and license/security impact |

## 4. Data and environment safety

- Local and automated tests use synthetic fixtures or dedicated test services.
- Preview/staging uses the dedicated non-production Supabase project. The build preflight must prove its project ref differs from Production.
- Never copy raw production customer data to a lower environment.
- Never put service-role credentials or provider secrets in client-side variables, preview bundles, logs or source control.
- Reusable configured E2E/customer accounts must not be mutated or deleted. Use scoped disposable resources for write journeys.
- Destructive cleanup must be keyed to a resource created by the same test run and must fail closed when ownership cannot be proven.
- Tests that can send messages, initiate checkout, charge, invite users, or call external providers require explicit sandbox/mock routing.
- Production verification is separate from Preview validation and must follow the existing operational authorization boundary.

## 5. Evidence requirements

Every required check records:
- Exact candidate commit SHA.
- Command or workflow/job name.
- Environment and relevant non-secret configuration identity.
- Timestamp and run URL/artifact reference.
- PASS / FAIL / BLOCKED / NOT RUN result.
- Failure detail and remediation or accepted exception owner.

A check on an earlier commit does not certify a later commit. A queued job is not a pass. A blocked Preview due to deployment quota remains blocked, not silently waived. A green build is not a live release.

## 6. Gaps and follow-up work

1. Complete branch protection/ruleset inspection; the current GitHub connector does not expose those endpoints.
2. Audit the broader production E2E suite test-by-test for writes, external side effects, cascade cleanup and ownership guards before enabling `run_full_e2e`.
3. Verify test fixture isolation and cleanup in CI, including any reusable configured E2E identity.
4. Add a machine-readable test-to-risk registry only after this map is independently reviewed and reconciled with the real workflows; do not create duplicate runners.
5. Confirm current CI exact-head results and run a fresh isolated Preview when the Free/Hobby deployment allowance permits.

---

**FND-005 rule:** risk determines the proof. Existing infrastructure is reused first; new gates are added only to close evidenced gaps.
