# Avenize Foundry Capability Audit — 2026-12-30

**Workstream:** FND-002 / FND-003  
**Repository ref inspected:** `integration/avenize-master-workstream-20261228`  
**Audit type:** Source/configuration and environment-metadata inspection  
**Status:** Partial; runtime/CI and live Preview verification still required

## Executive finding

Avenize already has substantial engineering machinery: a canonical GitHub Actions CI workflow, an evidence-first agent harness, a fail-closed governance engine, database migration/RLS tests, Vercel Preview controls, and a separate optional Cloudflare Preview workflow.

Foundry should orchestrate and strengthen these existing controls rather than create duplicate pipelines.

One important Preview assurance gap was identified: the Vercel build command required a real Supabase URL and publishable key and verified the built artifact, but did not activate the existing project-reference isolation check. The same repository already had a reusable `REQUIRE_PREVIEW_ISOLATION` mode, but its explicit workflow wiring was in the optional Cloudflare Preview lane, which is disabled by default. The active Vercel Preview lane therefore needed its own enforced check.

## 1. Existing CI and test capabilities

Inspected `.github/workflows/ci.yml` and `package.json` on the integration branch.

The canonical CI workflow:
- Runs on pull requests targeting `main` and `integration/**`, plus selected pushes and manual dispatch.
- Uses read-only `contents: read` permissions.
- Uses per-ref concurrency with cancellation to avoid stale parallel runs.
- Includes Agent Harness, Type Check, Lint, Schema Drift, Python Security and Manifest Tests, Session Lifecycle Contract, Design Constitution, Anti-Slop, UI/UX Constitution, UI Contract, Localization Catalog, Unit Tests, and a Postgres 15 migration/RLS test job.
- The database job applies the migration chain to an isolated Postgres 15 service and runs cross-tenant RLS, relationship graph authorization, money-table lockdown, service-role RPC, public RPC, quote portal, passkey rate-limit, platform error-ingest, payment settlement, and other database regressions.

These are workflow definitions, not proof that a current candidate's jobs have run or passed. Exact-head CI evidence remains mandatory.

## 2. Existing agent harness

Inspected `scripts/agent-harness-gate.mjs`.

The harness checks:
- Required engineering-harness and capability-registry files.
- Required deterministic package scripts.
- CI read-only permissions and expected CI jobs.
- Manual-only/read-only production browser certification.
- Evidence vocabulary and the rule that model output is not proof of success.

It emits structured JSON evidence and fails on required-control omissions. Foundry should extend this harness only where a real gap is proven; do not create a competing agent-control framework.

## 3. Existing governance engine

Inspected `scripts/governance/avenize_governance.py`.

The governance engine:
- Runs constitutional validators and computes a deterministic report.
- Treats blocking `UNKNOWN` results as release-blocking, not healthy.
- Exposes focused drift, contract, security, E2E and reconciliation modes.
- Emits `RELEASE APPROVED` or `RELEASE BLOCKED` with reasons.

This is a strong foundation for Foundry certification. Its individual validators, report freshness, and CI wiring still need separate validation before any release status is trusted.

## 4. Existing deployment and environment controls

Inspected `vercel.json`, `scripts/vercel-ignore-command.mjs`, `scripts/verify-deploy-env.mjs`, `scripts/verify-vercel-build.mjs`, and the integration branch's Cloudflare Preview workflow.

Confirmed source-level behavior:
- Vercel production deployment from `main` is disabled.
- Automatic Vercel aliases are disabled.
- The Vercel ignore command skips documentation-, test-, and workflow-only changes to conserve the Free/Hobby build allowance; it builds non-main code-bearing branches.
- Vercel build preflight requires a valid Supabase URL and publishable/anon key, then builds and verifies the resulting JavaScript artifact, including placeholder rejection and Meta Pixel configuration.
- The Cloudflare PR Preview workflow is disabled by default. If explicitly enabled, it validates preview/production Supabase project-ref inequality and uses dedicated Preview Supabase URL/key secrets; it does not fall back to production credentials.
- The Vercel project metadata shows the Supabase URL and publishable key are separately scoped to Preview and Production. Preview comments identify the staging backend; production comments identify the production backend. Values were not decrypted or copied.

### Gap and corrective implementation

Before this change, Vercel's `buildCommand` activated `REQUIRE_DEPLOY_ENV=1` but not `REQUIRE_PREVIEW_ISOLATION=1`. Therefore the Vercel preflight did not itself require the preview and production project refs to be present and different, even though the verifier already supported that mode.

Implemented on this Foundry branch:
1. Vercel's build command now scopes `REQUIRE_PREVIEW_ISOLATION=1` to `VERCEL_ENV=preview` only. Both Preview and Production builds still require `REQUIRE_DEPLOY_ENV=1`; Production is not incorrectly required to carry Preview-only project-ref variables.
2. Added Preview-only, non-secret `PREVIEW_SUPABASE_PROJECT_REF` and `PRODUCTION_SUPABASE_PROJECT_REF` variables to the `fabric` Vercel project. The values are project identifiers only; the production ref is supplied to Preview builds solely for inequality checking.
3. Updated the deployment contract test to require the isolation flag.
4. Added positive and negative runtime-test cases: the isolated Preview URL passes; a production URL or a Preview ref equal to production fails.

No Supabase database or project setting was changed. No Vercel deployment was started. No production environment variable was changed. No paid plan was requested.

## 5. Verification state

| Check | Result | Evidence / limitation |
|---|---|---|
| Repository source inspection | PASS | Exact integration-branch files fetched and inspected |
| Vercel environment metadata | PASS | Names, targets and comments inspected with values withheld |
| Preview project identities | PASS | Supabase project inventory identifies one active staging project and one active production project |
| Vercel isolation build guard | IMPLEMENTED | `vercel.json` updated on Foundry branch |
| Deployment contract assertions | IMPLEMENTED | `tests/frontend/lib/deployContract.test.ts` updated |
| Positive/negative preflight tests | IMPLEMENTED, NOT RUN | Added to Vitest; exact-head CI pending |
| Fresh Vercel Preview build | NOT RUN | Free/Hobby daily deployment quota constraint; no upgrade attempted |
| Production deployment | NOT RUN | Explicitly out of scope |
| Independent certification | NOT COMPLETE | Requires exact-head CI and a successful isolated Preview artifact |

## 6. Remaining FND-002 audit work

1. Inventory all active workflows, their triggers, permissions, concurrency, required status checks and artifact retention.
2. Map branch protection and integration/release policy to the actual active base branch.
3. Inspect test fixtures for production side effects, reusable-account mutation, and unsafe cleanup.
4. Map existing local verification scripts to CI jobs and identify gates that exist but are not wired.
5. Verify the freshness and provenance of evidence artifacts and ensure every result is tied to an exact commit.
6. Map release, rollback and monitoring procedures without initiating a production operation.

## 7. Production browser certification and test-account safety

Inspected `.github/workflows/production-browser-certification.yml`, `scripts/run-production-auth-funnel.mjs`, and `scripts/e2e-production.sh`.

Confirmed source-level controls:
- The production browser certification workflow is manual-only (`workflow_dispatch`); it does not run automatically on pushes or pull requests.
- The workflow uses read-only GitHub repository permissions and requires an explicitly supplied base URL.
- The shell gate uses a dedicated configured E2E account when both E2E email and password are present. In that mode, it does not set a disposable-user ID; onboarding, CRM/task/calendar writes, checkout initialization, and cleanup are guarded by the disposable-user ID, so the configured account's existing business is not intentionally mutated or deleted.
- When dedicated credentials are absent or incomplete, the script requires the service-role credential, provisions a timestamped disposable account, gates write journeys on the newly returned user ID, and only performs destructive cleanup when that disposable-user ID is known.
- The broader production E2E suite is an explicit manual workflow input and was not run as part of this audit.

This is source-level evidence, not proof of a live production run or a complete audit of every test in the broader E2E suite. Review every write-capable test and cascade/cleanup path before enabling the broader suite.

## 8. FND-004 feature workspace and PR evidence templates

Inspected the existing `.github/PULL_REQUEST_TEMPLATE.md` before extending it; no duplicate PR template was created.

Implemented on the Foundry branch:
- Extended the existing PR template with work-item ownership and impact evidence, isolated-environment and non-production-data checks, forward-only migration expectations, tenant/authorization negative controls, cross-module compatibility, recovery planning, exact-head evidence, and separate production authorization boundaries.
- Added `docs/engineering/FOUNDRY_FEATURE_WORK_ITEM_TEMPLATE.md` with reusable sections for user outcome, acceptance criteria, impact mapping, risk classification, environment/data plan, construction, test proof, integration/recovery, evidence-based lifecycle transitions, blockers, and closure criteria.

The templates are committed to the Foundry feature branch and fetched back for content verification. They are not yet merged or certified as repository policy. FND-004 remains implemented pending exact-head CI and independent review.

## 9. FND-005 risk-based test strategy

Implemented `docs/engineering/FOUNDRY_RISK_BASED_TEST_STRATEGY.md`.

The strategy classifies changes R0–R5 by the highest credible risk, from documentation-only work through security/tenant boundaries and irreversible data/payment changes. It maps existing Avenize package commands and GitHub Actions jobs to their actual proof value and limitations, defines change-to-test selection, reinforces non-production data/credential isolation, and specifies exact-commit evidence requirements.

This is deliberately a reuse-first test map, not a new CI runner or a claim that every listed test currently passes. Branch-protection/ruleset inspection and broader E2E write/cascade cleanup review remain open. FND-005 is implemented as a strategy document; wiring and independent review are pending.

## 10. FND-006 controlled integration and release certification record

Implemented `docs/engineering/FOUNDRY_RELEASE_CERTIFICATION_TEMPLATE.md`.

The template records the exact candidate SHA, target environment, affected surfaces, risk classification, required evidence, Preview/Production isolation, independent review, operational readiness, rollback/forward recovery, separate production authorization, post-release checks, and distinct lifecycle states.

It explicitly states that the template does not itself authorize a production action and that approval is invalidated by a changed SHA or material target/configuration change. This is a reusable certification record, not an automated certification or a release approval. Validation and integration with the existing release workflow remain pending.

## 11. FND-007 initial internal workbench surface

Implemented:
- `src/components/riverways/FoundryWorkbench.tsx` provides an initial internal engineering workbench with Foundry work areas, evidence-based lifecycle, links to the active implementation PR and reusable templates, and environment-safety boundaries.
- `src/pages/RiverwaysAdmin.tsx` exposes the workbench as a section inside the existing River Ways Admin Control Plane. No standalone public or customer route was added.
- The existing page calls `is_riverways_admin()` and returns an access-denied state before rendering any admin section. The Foundry panel adds no new RPC, database table, customer-data access, deployment action or payment action.
- `tests/frontend/lib/foundryWorkbenchContract.test.ts` adds source-contract checks for the authenticated River Ways admin route, server-side allowlist gate, and non-mutating workbench boundary.

This is the first UI shell, not yet a live engineering dashboard. It links to authoritative GitHub evidence instead of inventing or caching CI/deployment status. Live evidence ingestion, work-item creation, test orchestration and controlled integration actions remain future increments. Exact-head CI and independent review are still pending.

## 12. Next ordered actions

| Priority | ID | Action | Required evidence |
|---:|---|---|---|
| P0 | FND-003 | Run exact-head deployment contract tests and canonical CI | Passing checks on the Foundry PR head; failures fixed, not waived |
| P1 | FND-002 | Complete workflow, branch-protection and test-fixture audit | Workflow/control matrix and evidence-linked gap list |
| P1 | FND-003 | Obtain a fresh Vercel Preview when Free/Hobby quota permits | READY deployment for exact head, artifact integrity pass, staging backend confirmed |
| P2 | FND-004 | Validate reusable feature workspace and PR evidence templates | Exact-head checks and independent template review |
| P2 | FND-005 | Independently review risk-based test strategy and map any proven gaps to existing CI | Exact-head evidence; no duplicate pipelines; negative controls retained |

---

**Conclusion:** Foundry has begun by reusing existing Avenize engineering infrastructure and closing a specific Preview isolation assurance gap. This is partial implementation, not a declaration that Foundry, the Ads Gate, or Avenize is certified or released.
