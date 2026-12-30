# Avenize Foundry — Permanent Engineering System

**Owner:** River Ways Enterprise  
**Repository:** `River-Ways/fabric`  
**Status:** Standing workstream; initial governance foundation  
**Effective date:** 2026-12-30  
**Lifecycle:** Continuous — no planned completion date

## 1. Purpose

Avenize Foundry is River Ways Enterprise's private engineering environment and operating system for continuously designing, constructing, testing, upgrading, integrating, certifying, and monitoring Avenize.

Foundry is not a customer-facing Avenize module and is not a one-off project. It operates in parallel with product delivery throughout Avenize's lifecycle.

Its central promise is:

> Build and prove changes away from production; integrate only changes whose compatibility, security, and release readiness have been demonstrated.

## 2. Permanent operating principles

1. **Production protection:** unfinished work never runs against or writes to production customer data.
2. **Independent construction:** each material feature or upgrade has an isolated branch and an appropriate development/preview environment.
3. **Environment separation:** development, test, preview/staging, and production have distinct credentials and data boundaries. Preview builds must never receive production Supabase credentials.
4. **Evidence before status:** implemented, tested, independently validated, integrated, certified, released, and monitored are different states.
5. **Forward-only data evolution:** database changes are additive/forward-only where possible; never rewrite applied migration history or replay an old migration chain blindly against production.
6. **Compatibility before integration:** verify contracts, APIs/RPCs, permissions, schemas, events, navigation, and dependent modules.
7. **Progressive exposure:** use feature flags or equivalent controls when a change can be safely gated; flags do not replace authorization or server-side security.
8. **Reversibility:** every release plan identifies rollback or a safe forward-recovery path, including database implications.
9. **Independent review:** high-risk security, authorization, payment, data, and migration changes require independent validation.
10. **Cost discipline:** remain within the approved Vercel Free/Hobby allowance; do not upgrade or incur paid infrastructure commitments without explicit approval.
11. **Preserve provenance:** do not delete or blindly merge existing branches and PRs. Reconcile work onto a controlled integration path with exact commit evidence.
12. **Least privilege:** Foundry access is restricted to River Ways Enterprise authorised engineering personnel. A customer business owner, subscription, or signup never confers platform-administrator access.

## 3. Foundry work areas

| Work area | Responsibility | Exit evidence |
|---|---|---|
| Architecture Studio | Requirements, impact analysis, contracts, dependencies, design | Reviewed technical plan and affected-surface map |
| Construction Yard | Isolated feature and upgrade implementation | Branch, scoped diff, implementation notes |
| Testing Laboratory | Unit, integration, browser, accessibility, security, performance, regression tests | Reproducible test results and failure coverage |
| Integration Workshop | Cross-module, schema, API/RPC, role and data compatibility | Exact-head integration checks |
| Upgrade Centre | Replacement, refactoring, dependency and platform upgrades | Before/after behavior and regression evidence |
| Security & Reliability Lab | Threat modelling, RLS, authorization, secrets, resilience and observability | Security review and negative-control evidence |
| Certification & Release | Release criteria, staged rollout, rollback and sign-off | Certification record and release decision |
| Engineering Control Room | Portfolio, blockers, CI, preview, incidents and evidence | Current ordered workstream register |

These are logical work areas first. They should not become eight disconnected applications or duplicate existing CI/governance systems.

## 4. Environment model

| Environment | Purpose | Data and credentials |
|---|---|---|
| Local development | Individual implementation | Local or synthetic data; developer-scoped credentials |
| Automated test | Repeatable unit, contract, migration and E2E tests | Ephemeral fixtures and isolated test services |
| Preview / staging | Integrated browser and product validation | Dedicated non-production Supabase project and preview-only secrets |
| Production | Customer service | Production secrets and customer data; protected release path only |

Rules:
- Never copy production customer data into development or preview. Use synthetic fixtures or formally sanitised datasets.
- Never expose service-role keys or privileged secrets to browser bundles, PR previews, logs, or source control.
- A test that can create, update, charge, email, invite, or delete must use disposable fixtures and prove cleanup boundaries. Reusable configured customer/E2E accounts are read-only.
- Database migration rehearsals run against isolated databases before any production proposal.
- Production changes to customer data, payments, secrets, DNS/domain, or hosting traffic remain protected operations with their existing approval requirements.

## 5. Feature lifecycle and release gates

A feature moves through the following states in order:

1. **Proposed** — user/customer outcome and acceptance criteria are clear.
2. **Designed** — existing capabilities, affected modules, contracts, schema, permissions, dependencies, and rollback implications are mapped.
3. **Constructing** — implementation occurs on an isolated branch.
4. **Locally verified** — targeted type, lint, unit, and static checks pass.
5. **Tested** — relevant integration, migration, browser, accessibility, security, performance, and regression tests pass.
6. **Independently validated** — a separate review verifies the result and test quality; critical negative controls are exercised.
7. **Integrated** — exact candidate commit passes cross-module and shared CI checks.
8. **Certified** — release criteria, operational readiness, monitoring, and rollback are documented and accepted.
9. **Released** — approved deployment is completed and independently observed.
10. **Monitored** — production signals and customer impact are checked; regressions reopen the work item.

A later state must never be inferred from an earlier one. A green check on an earlier commit does not certify a newer head. A Preview deployment is not a production release.

## 6. Integration and upgrade rules

- Keep changes small, scoped, reviewable, and attributable to a work item.
- Identify every module, route, RPC, table, policy, event, job, entitlement, and external integration that may be affected.
- Preserve existing behavior unless a documented product decision explicitly changes it.
- For replacements, run old and new behavior against the same synthetic cases and compare outputs before switching.
- Prefer expand/migrate/contract for schema changes: add compatible structures, migrate safely, verify consumers, then remove obsolete structures in a separately gated change.
- Feature flags must default to the safe state and be enforceable server-side where access or data security is involved.
- Keep unrelated feature branches and draft PRs intact; reconcile by exact ancestry and tree/diff review.

## 7. Minimum test strategy

Select tests based on actual risk and affected surfaces; do not run a superficial universal checklist and call it certification.

- Unit tests for deterministic business logic.
- Contract tests for TypeScript/API/RPC/schema expectations.
- Migration tests on a clean isolated database and, where relevant, a representative upgrade path.
- RLS and authorization attack tests, including cross-tenant and unauthorised-role negative controls.
- Integration tests across affected modules and external providers.
- Browser and mobile journey tests for changed user flows.
- Accessibility and responsive-layout checks for UI changes.
- Performance and resilience checks where behavior or load characteristics change.
- Regression tests for the original defect and neighboring critical paths.

Test failures must be fixed or explicitly classified with evidence. Do not weaken a gate, delete a negative control, or relabel an untested condition to obtain a pass.

## 8. Control Room register format

Maintain one ordered register for the active Foundry portfolio. Each item records:

- Priority and workstream ID
- User/business outcome
- Scope and affected surfaces
- Current state and next action
- Owner
- Branch, PR, and exact candidate commit
- Checks run, exact results, and timestamps
- Open blockers and dependencies
- Risk classification
- Rollback/recovery approach
- Release decision and post-release monitoring evidence

The register must distinguish **implemented / verified / independently validated / integrated / certified / released / monitored**. Never mark an item closed while required evidence or blockers remain.

## 9. Initial implementation sequence

This first sequence establishes Foundry without destabilising Avenize or duplicating the existing delivery machinery.

| Order | ID | Work item | Completion evidence | Initial status |
|---:|---|---|---|---|
| 1 | FND-001 | Establish Foundry charter, boundaries and lifecycle | This charter reviewed and merged through controlled PR | Implemented in branch; review pending |
| 2 | FND-002 | Inventory existing CI, governance, branch, Preview, test and release capabilities | Capability map with reuse/gap decisions | Partially audited; see AVENIZE_FOUNDRY_CAPABILITY_AUDIT_2026-12-30.md |
| 3 | FND-003 | Define and verify isolated Preview/test environment contract | Automated fail-closed checks; no production credential leakage | Preview-only isolation preflight scoped to Vercel Preview; production build retains required-env validation without Preview-only refs; exact-head CI and fresh Preview build pending |
| 4 | FND-004 | Establish feature workspace and branch template | Reusable branch/PR checklist and ownership/evidence template | Implemented: shared PR template extended and feature work-item template added; validation pending |
| 5 | FND-005 | Establish test laboratory entry/exit criteria | Risk-based test matrix mapped to existing workflows; independent review and machine-readable wiring pending | Implemented: initial risk-based test strategy documented; validation pending |
| 6 | FND-006 | Establish controlled integration and certification record | Exact-head evidence, review and release/rollback checklist | Implemented: release certification record template added; validation and workflow integration pending |
| 7 | FND-007 | Establish Engineering Control Room reporting | Ordered register and evidence-linked status view | Initial internal workbench shell implemented inside Riverways Admin; live evidence ingestion and workflow actions pending |

## 10. Current repository capabilities to reuse

The repository already exposes scripts for several engineering controls. Foundry must inventory and reuse them before adding parallel tooling:

- `npm run typecheck`
- `npm run lint`
- `npm run test:unit`
- `npm run test:e2e`
- `npm run test:ui-contract`
- `npm run avenize:control-plane`
- `npm run avenize:governance:check`
- `npm run avenize:governance:drift`
- `npm run avenize:governance:contracts`
- `npm run avenize:governance:security`
- `npm run avenize:harness`
- `npm run avenize:codebase-closure`
- `npm run verify:deploy-env`
- `npm run avenize:ads-readiness`

The existence of a script is not proof that it is reliable, correctly scoped, safe, or passing. FND-002 must inspect implementation, workflow wiring, fixtures, permissions, and exact recent results.

## 11. Initial register and known boundaries (2026-12-30)

| Priority | Workstream | Current evidence/status | Next action |
|---:|---|---|---|
| P0 | Active Avenize integration and security | Draft integration PRs and exact-head checks remain distinct; PR #1164 is a controlled integration candidate, PR #1206 records a newer authorization correction candidate. Neither is certified by this charter. | Reconcile exact ancestry and CI; preserve branches; close tenant/RLS/migration blockers before release. |
| P1 | FND-001 Foundry charter | Charter committed on the Foundry feature branch; not yet reviewed or merged. | Review and merge through a draft PR only after repository/path and governance checks. |
| P1 | FND-002 Existing engineering capability inventory | Partial source audit completed for package scripts, canonical CI, agent harness, governance engine, Vercel config and Preview environment metadata. See capability audit report. | Complete workflow inventory and branch protection; review the broader E2E suite's write/cascade/cleanup paths and exact-head CI evidence. |
| P1 | FND-003 Environment isolation | Vercel Preview-only Supabase URL/key metadata confirmed; build preflight now requires distinct preview and production project refs. New ref variables are Preview-scoped. No values decrypted. | Verify exact-head CI and a fresh Vercel Preview build when Hobby quota permits; do not upgrade the plan. |
| P2 | FND-004 Feature workspace and work-item templates | Shared PR template now includes Foundry-specific evidence, isolation, compatibility, recovery and state-transition gates; reusable feature work-item template added. | Validate templates on exact-head CI and independent review. |

### Explicit non-actions

This charter does not authorise or perform a production deployment, production database migration, customer-data mutation, payment action, secret disclosure/rotation, DNS/domain change, Cloudflare traffic change, or paid infrastructure upgrade. Those remain separately gated.

---

**Standing decision:** Avenize Foundry remains active for as long as Avenize exists. Its scope and priorities evolve continuously; it has no final completion date.


## 12. Live register update — 2026-12-30 13:05 WAT

This addendum is the current evidence overlay for the initial register above. It does not imply integration or release.

| Priority | ID / workstream | State and exact evidence | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA enforcement | **Defect identified; fix implemented, verification pending.** Exact-head CI on prior Foundry head `ddf0e0591a203e15f1a46091863cad2c7fcde434` failed in both `Schema Drift Check`'s `migration-test` and `CI`'s `Migrations Apply Clean`. The negative-control assertion exposed `control_plane_set_riverways_admin` inserting `mfa_required=false` and not upgrading that field on reactivation. Added `supabase/migrations/zzzzzzzzzzzz_require_mfa_for_control_plane_admin_activation.sql` on commit `e6c238940cf3e82da91ca59201064eb3de6a67df`; activation now sets `mfa_required=true` for both insert and conflict-update paths. | Exact-head migration tests and CI must pass; inspect the resulting migration/test logs and confirm AAL1 denied/AAL2 allowed. No production database change. |
| P1 | FND-001 — Charter | Implemented on Foundry branch; not independently reviewed, merged, or certified. | Review and retain the current register as the source of truth. |
| P1 | FND-002 — Capability and security-test audit | Partial audit. The current CI already contains the negative-control test that found the MFA defect; this is useful existing machinery and should be reused. Branch protection/rulesets and the broader E2E write/cascade/cleanup inventory remain unaudited. | Complete the missing branch-protection and E2E safety inventory after the current migration failure is closed. |
| P1 | FND-003 — Environment isolation | Preview-only preflight and env scoping are implemented in the earlier PR changes. A new exact-head Vercel Preview has not been obtained; Vercel status still reports the Free/Hobby build-rate limit. | Retry a Preview only when the existing quota permits; do not upgrade the plan or alter Production env values. |
| P1 | FND-004 — Feature workspaces/templates | Implemented in the Foundry PR; exact-head CI remains the verification gate. | Recheck source-contract tests on the new head. |
| P1 | FND-005 — Risk-based test strategy | Documented; independent review and machine-readable wiring remain open. | Validate risk mapping against existing workflow jobs; avoid duplicate test runners. |
| P1 | FND-006 — Release certification record | Template implemented; workflow integration and independent review remain open. | Wire evidence references only after lifecycle and required checks are validated. |
| P1 | FND-007 — Engineering Control Room | Initial non-mutating internal workbench shell implemented inside River Ways Admin. It is not a live CI dashboard and does not execute commands. | Build read-only evidence ingestion with explicit freshness and source timestamps; keep mutation actions out until authorization and audit controls are designed. |

### Current exact-head validation

- Foundry PR: [#1220](https://github.com/River-Ways/fabric/pull/1220), draft and unmerged.
- Candidate head: `e6c238940cf3e82da91ca59201064eb3de6a67df`.
- New PR-triggered runs for this head are queued: CI, Schema Drift Check, Brand Constitution, Launch Performance, and Cloudflare PR Preview. No pass is claimed for these queued runs.
- Previous-head CI had most jobs pass, but `Unit Tests` and `UX Gate` were still running at the last job snapshot; migration apply failed on the MFA assertion.
- Vercel combined status is a Free/Hobby build-rate-limit failure, not evidence of a failed source build.
- No fresh Vercel Preview, production deployment, production database write, customer-data change, payment action, secret change, DNS/domain change, or paid-plan upgrade was performed.

**State discipline:** the MFA correction is implemented but not verified; FND-001–FND-007 remain open until their individual exit evidence is satisfied.


## 13. Security remediation continuation — 2026-12-30

The first MFA migration fix exposed a required certification-path adjustment. The existing production certification helper authenticated its disposable operator with password-only AAL1, which would correctly be denied after MFA became mandatory. The certification path has therefore been updated rather than relaxing the operator policy.

- `scripts/governance/production_certification.py` now enrolls a TOTP factor for its disposable certification identity, challenges and verifies it, and uses only the resulting elevated session. The generated factor secret is held in memory and is not printed or persisted; the disposable user and factor are removed by the existing cleanup path.
- Dedicated certification identities now require `E2E_TOTP_SECRET` from the protected runtime/CI secret store and a verified TOTP factor. Missing configuration fails closed; password-only authentication is not treated as certification.
- `tests/security/test_production_certification_mfa.py` adds RFC 6238 reference-vector, secret-whitespace normalization, and mocked challenge/verify contract coverage. The CI Python security workflow already discovers `tests/security/test_*.py`.
- The helper and tests are implemented on the current candidate branch; they have not yet been executed by the branch's exact-head CI.

| Priority | ID / workstream | Updated state | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA enforcement | Migration fix implemented at `e6c238940cf3e82da91ca59201064eb3de6a67df`; certification AAL2 path implemented at `8d2d6c34d7b4ef425e7945e9457b6b2d0305eff9`; unit tests added at `1d103c5669d706287e3401bc89f2ebf0470ed38a`. Verification pending. | Require exact-head `Migrations Apply Clean`, `Schema Drift Check`, and `Python Security and Manifest Tests` to pass; inspect job logs and AAL2/negative-control assertions. |
| P1 | Foundry PR #1220 | Draft, unmerged. Current candidate before this register-only commit: `1d103c5669d706287e3401bc89f2ebf0470ed38a`. | Re-fetch the new head after this commit and use only checks attached to that exact SHA. |

No production database, live identity, payment, secret, DNS, deployment, or paid infrastructure operation was performed.


## 14. Exact-head test correction — 2026-12-30

The first CI execution of `tests/security/test_production_certification_mfa.py` found two test defects, not a production-code failure:
- The RFC 6238 fixture contained a mistyped Base32 secret (`...GYT3...` instead of the RFC vector's `...GY3...`).
- The challenge/verify unit test asserted a fixed code while the implementation correctly generated a time-dependent code from the live clock.

Corrected both fixtures: use the RFC Appendix B secret exactly and mock the TOTP generator in the API-contract test, while independently checking the RFC vector at the fixed reference timestamp. This preserves a deterministic test without changing the runtime algorithm or relaxing MFA.

- Corrective test commit: `8a4aadde40e14ec73fb5468daa042e261ab76587`.
- New exact-head CI run: 16717; Schema Drift Check run: 13465; both queued at the time of this update.
- Earlier run 16693's Python Security job failed only on the two new test assertions described above. The other completed jobs reported success; migration apply and the remaining queued jobs had not yet completed.
- Current candidate remains draft and unmerged. No pass is claimed for the corrected exact head.


## 15. Migration naming correction — 2026-12-30

Reviewing the forward migration exposed a packaging defect before certification: the initial filename used a non-numeric `zzzz...` version prefix. Supabase migration versions must use the timestamped migration convention. Corrected before any database application:
- Canonical migration is now `supabase/migrations/20261230131500_require_mfa_for_control_plane_admin_activation.sql`.
- Removed the invalid non-timestamp filename from the feature branch.
- New file commit: `02d7bf4e241d3d6443a798299b5c1a863d1fd60f`; removal commit: `921e585dd2a1a3620c71b12178c45b40b0a4c027`.
- The migration remains branch-only and has not been applied to any database.
- Exact-head CI for the renamed migration is awaiting workflow creation/runner dispatch; no migration pass is claimed.

This is a corrective packaging change, not a schema deployment. P0 remains open until both clean migration application and the negative-control security tests pass on the exact PR head.


## 16. SECURITY DEFINER caller-identity correction — 2026-12-30

A deeper review of the original control-plane bridge found a second security/availability defect: it compared `current_user` with `service_role` inside a `SECURITY DEFINER` function. PostgreSQL executes that function as its owner, so `current_user` identifies the definer, not the invoking JWT role. The new forward migration now authorizes from the signed request JWT role claim using `auth.jwt() ->> 'role'`, while retaining the fixed search path and explicit revoke/grant boundary. Supabase documents that SECURITY DEFINER executes as the creator and that `auth.jwt()` exposes the request JWT claims. This correction was implemented in commit `7a6404452784061a0d055231aea096a5d5cdf3c6`.

Added `tests/security/test_riverways_admin_mfa_migration.py` (commit `7484e60cae2121dd050096b7b53edbe15328d8ed`) to guard:
- Numeric timestamp migration naming.
- Caller JWT role authorization instead of `current_user`.
- MFA true on both insert and reactivation.
- Execute privileges revoked from public/anon/authenticated and granted only to service_role.

This is source-contract coverage; it does not replace live PostgreSQL role/negative-control tests. Exact-head CI and clean migration application remain mandatory before this item can be certified.


## 13. Live register update — security regression trace and remediation

- **P0 — River Ways platform-admin MFA enforcement:** the first exact-head CI run exposed that the final-order migration `zzzz…_service_role_rpc_claim_guards.sql` redefined `control_plane_set_riverways_admin` after the timestamped migration and restored `mfa_required=false`. This was the effective runtime definition despite the earlier migration being correct.
- Corrected the final-order migration so both first activation and reactivation set `mfa_required=true`; its in-migration verification now asserts the effective function definition preserves that invariant. Added a source-contract test specifically for the final-order migration so a future last-definition-wins regression is caught.
- Corrected the whitespace-normalization TOTP fixture to use the exact RFC 6238 Appendix B secret. The original whitespace fixture had transposed two Base32 characters; runtime TOTP code and the reference-vector expectation were not weakened.
- Latest remediation commits: `b4742538e66ed31a8abb76489d9dc0c8d7cc27c3` (final-order SQL guard) and `80f1c5534827ee3ec1820c5b611fbf746438ee08` (final-order regression test). TOTP fixture correction: `75e504ad4b89c92ffb44c113e2aec6d2f93ff6dc`.
- Exact-head reruns were dispatched for head `80f1c5534827ee3ec1820c5b611fbf746438ee08`: CI run `52752111742` and Schema Drift Check run `52752111752`. At register update time, their jobs were queued; no pass is claimed.
- **Next:** inspect both migration suites and Python security suite on the exact head; then run the service-role positive control plus anon/authenticated/subject-only negative controls. Keep P0 open until all pass. Production migration remains unapplied.
- Other open Foundry workstreams remain unchanged: FND-001 review; FND-002 branch-protection and full E2E side-effect audit; FND-003 fresh Preview blocked by Vercel Free/Hobby build quota; FND-004 exact-head verification; FND-005 independent review/workflow wiring; FND-006 certification workflow integration; FND-007 read-only live evidence ingestion.


## 14. Exact-head CI finding — test scope corrected

- On exact head `c777063d389341234ad164747b9ad5cfc7d351c7`, CI reported 59 Python security/manifest tests with one failure: the final-order MFA source-contract test searched the entire migration file for a forbidden `VALUES (..., false)` fragment. That migration legitimately contains other RPCs with unrelated boolean values, so the assertion was too broad; it did not indicate that the River Ways admin bridge had reverted.
- Corrected the test to isolate the `control_plane_set_riverways_admin` function body and its migration verification block before checking the MFA invariant. This makes the regression assertion specific to the effective admin bridge and avoids false positives from unrelated functions.
- Fix commit: `9598c9e7126d804bf687759e5afa96adb597296b`.
- The same exact head `c777063d389341234ad164747b9ad5cfc7d351c7` had passing Migration Apply Clean, Schema Drift, Type Check, Lint, Unit Tests, and the other completed CI jobs; CI as a whole remained blocked by the one Python test failure and an in-progress UX Gate.
- New exact-head CI run `52754394281` and associated checks were dispatched for `9598c9e7126d804bf687759e5afa96adb597296b`; queued at this update. P0 remains open until the corrected Python suite, all CI jobs, and isolated role positive/negative controls pass.


## 15. Security test isolation hardening

- Changed all JWT claim fixtures in `tests/database/18_service_role_rpc_claim_guards.sql` to transaction-local `set_config(..., true)` rather than session-level settings. The test already wraps its fixture work in `BEGIN/ROLLBACK`; the claim state now follows the same transaction boundary and cannot leak into later work performed on a reused database session.
- Commit: `e619bf39e57d90c2a9fb0e54ffd18f83125a76f1`.
- This is test isolation hardening only; no production identity, database, or configuration was changed.


## 14. Live register update — 2026-12-30 14:02 WAT

| Priority | ID / workstream | State and exact evidence | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA enforcement | The migration, SECURITY DEFINER caller-role guard, AAL2 certification path, and cleanup hardening are implemented. Full CI on prior candidate `8d5172aa14a505a8fcabb7277aa62c2d94ba3870` completed successfully: CI run `52754581365` (including Migrations Apply Clean, Service-role RPC claim guards, Python Security and Manifest Tests, and Playwright E2E); Schema Drift `52754581440`; Brand Constitution `52754581485`; Launch Performance `52754581432`. Source review then found remaining session-scoped JWT fixtures in `tests/database/18_service_role_rpc_claim_guards.sql`; corrected all request-claim fixtures to transaction-local scope in commit `36b591dbb50b31345b70a35170d36974c4116a93`. | Re-run exact-head CI and Schema Drift on the new candidate; after green, independently validate AAL1 denied/AAL2 allowed and service-role-only activation against an isolated database. Production database remains untouched. |
| P1 | FND-001 — Foundry charter | Implemented; no submitted PR reviews or inline review threads on PR #1220 at this update. | Obtain independent review; do not mark merged or certified. |
| P1 | FND-002 — capability/security audit | CI inventory now confirms migration apply, RPC claim guards, Python security, schema drift, and Playwright E2E are wired and passed on the prior candidate. Branch protection/ruleset configuration and broader E2E write/cascade/cleanup inventory remain unaudited. | Complete branch protection and E2E safety audit using supported repository evidence; record any connector/API visibility limitation. |
| P1 | FND-003 — environment isolation | Preview-only guard remains implemented. Cloudflare PR Preview run `52754581519` completed via `preview-disabled`; it did not deploy a Preview. Vercel Free/Hobby quota still blocks fresh Preview evidence. | Retry only when existing quota permits; no plan upgrade. |
| P1 | FND-004–FND-006 — templates, risk-based testing, certification | Templates and initial strategy implemented; prior candidate checks green. Independent review and machine-readable workflow/evidence integration remain open. | Review workflow mapping and wire only verified evidence sources. |
| P1 | FND-007 — Engineering Control Room | Internal read-only workbench shell implemented; live CI/PR evidence ingestion not yet implemented. | Design read-only evidence model with source URL, exact SHA, status, observed-at time, and freshness/staleness rules before UI integration. |

**Candidate discipline:** commit `36b591dbb50b31345b70a35170d36974c4116a93` triggered fresh CI, Schema Drift, Brand Constitution, Launch Performance, and Preview workflow runs; these were queued at the time of this update. No pass is claimed for the new head. PR #1220 remains draft and unmerged. No production database, customer data, payment, secret, DNS/domain, production deployment, or paid-plan action was performed.


## 15. Live register update — 2026-12-30 14:02 WAT (governance audit and current candidate)

| Priority | ID / workstream | State and exact evidence | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA enforcement | Current PR head `c4260c544a76d9f9c3fcbabf66fbd363e435c3e4`. Prior exact-head full CI passed on `8d5172aa14a505a8fcabb7277aa62c2d94ba3870`, including migration apply, service-role RPC claim guards, Python security, and Playwright E2E. All seven JWT claim fixtures in `tests/database/18_service_role_rpc_claim_guards.sql` are now transaction-local. A Python source-contract test enforces that property; its regex was corrected and reviewed in `c4260c544a76d9f9c3fcbabf66fbd363e435c3e4`. Fresh exact-head CI `52756029753`, Schema Drift `52756029790`, Brand Constitution `52756029787`, and Launch Performance `52756029830` are pending. | Complete exact-head checks; then independently validate AAL1 denied/AAL2 allowed and service-role-only activation on an isolated database. Production remains untouched. |
| P1 | FND-001 — Foundry charter | Implemented on branch; PR #1220 remains draft and unmerged; no submitted reviews or inline review threads. | Obtain independent review; preserve draft state until exit criteria pass. |
| P1 | FND-002 — capability and repository governance | Active rulesets read: `Protect main` and `Secure`. Main ruleset requires one approving review and enforces deletion/non-fast-forward protections and linear history. It does not declare required CI status checks. Direct `/branches/main/protection` read returned HTTP 403 to the connected integration; branch-protection endpoint details are therefore unverified. | Propose required CI checks and review dismissal/last-push approval policy for independent owner review; do not change rulesets in this workstream without reviewed impact. Complete broad E2E side-effect audit. |
| P1 | FND-003 — Preview isolation | Preview preflight implemented. Cloudflare workflow is not a substitute for a Vercel Preview; Vercel Free/Hobby quota currently blocks fresh Preview evidence. | Retry within existing quota only; no upgrade. |
| P1 | FND-004–FND-006 — workspace, testing, certification | Initial templates and risk-based test strategy implemented; exact-head verification and independent review still required. | Validate template/workflow mapping and link exact CI evidence in certification record. |
| P1 | FND-007 — Engineering Control Room | Non-mutating Foundry shell implemented inside River Ways Admin; live evidence ingestion remains unimplemented. | Design read-only evidence ingestion with source URL, exact SHA, status, observed-at timestamp, and staleness policy. |

**Safety and state:** PR #1220 remains draft/unmerged. No production database, customer data, payment, secret, DNS/domain, production deployment, or paid infrastructure was changed. Do not infer a green current-head result from prior-head CI.

## 16. Live register update — 2026-12-30 14:49 WAT

| Priority | ID / workstream | State and exact evidence | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA enforcement | Timestamped migration, final-order migration guard, JWT-role authorization, MFA-on-activation/reactivation, TOTP certification path, and cleanup hardening are implemented. On candidate `11bb69bf8ba88c35fa89c839e809a02831ed5433`, CI `52771902502` passed the `Service-role RPC claim guards` SQL step and the separate Schema Drift migration-test job passed. The main `Migrations Apply Clean` job failed later in `tests/database/47_approval_business_scope.sql` before its approval assertions: fixture omitted required `leave_types.code`. Corrected fixture to provide `ANNUAL` in commit `75a40edafb349290da02485ac5458ed3b128bf64`. No workflow run is yet visible for this repair commit; its test result is unverified. | Obtain fresh exact-PR-head CI; confirm the full migration job and new fixture pass. Then independently validate AAL1 denied/AAL2 allowed and service-role-only activation against an isolated database. Production migration remains unapplied. |
| P1 | FND-001 — Foundry charter | Implemented; PR #1220 remains draft/unmerged; no independent review recorded. | Obtain independent review after exact-head CI is green. |
| P1 | FND-002 — capability/security audit | Migration/RPC and schema-drift suites are wired and exercised. Branch-protection required-check configuration remains unverified; broad E2E write/cascade/cleanup audit remains open. | Complete supported branch-protection and E2E side-effect audit; record visibility limits. |
| P1 | FND-003 — Preview isolation | Preview isolation guards implemented. Cloudflare Preview run `52771902477` completed through `preview-disabled`; it did not deploy. Vercel commit status for `75a40ed` is failure with the Free/Hobby build-rate-limit URL. | Retry only when existing quota permits; no paid-plan upgrade. |
| P1 | FND-004 — feature workspace/templates | Implemented; exact-head verification remains pending. | Verify all Foundry surfaces and contracts at the repaired head. |
| P1 | FND-005 — risk-based testing | Strategy and templates documented; independent review and machine-readable workflow integration remain open. | Review risk-to-test mapping and integrate only evidence-backed checks. |
| P1 | FND-006 — release certification | Template and MFA-aware certification script implemented; live certification and workflow integration remain open. | Validate script cleanup and AAL2 behavior on an isolated disposable target; do not run against production. |
| P1 | FND-007 — Engineering Control Room | Internal non-mutating workbench shell implemented; live evidence ingestion not yet implemented. | Design read-only evidence model with source URL, exact SHA, status, observed-at time, and freshness/staleness rules. |

**Candidate discipline:** latest repair commit is `75a40edafb349290da02485ac5458ed3b128bf64`. The previous candidate's passing jobs are not a substitute for a rerun on this commit. PR #1220 remains draft and unmerged. No production database, customer data, payments, secrets, DNS/domain, production release, or paid-plan action was performed.

## 17. Database fixture isolation follow-up — 2026-12-30 16:04 WAT

- The required `leave_types.code` fixture field was added to `tests/database/47_approval_business_scope.sql` in `75a40edafb349290da02485ac5458ed3b128bf64` after exact-head CI exposed the missing non-null value.
- A second source review found both JWT fixtures in the same test used session-scoped `set_config(..., false)` inside the enclosing `BEGIN/ROLLBACK`. Changed both to transaction-local `true` in `64c008822b2e97b9473e34ad36a3cea1a96c1317`. This prevents the synthetic actor/foreign-user claims from leaking into later tests on a reused PostgreSQL connection.
- Verified the commit diff contains exactly the two intended boolean changes; no authorization function or production data path changed.
- No GitHub Actions workflow run is currently visible for `64c008822b2e97b9473e34ad36a3cea1a96c1317`; no fresh test pass is claimed. The previous CI result is not transferable to this head. Vercel status remains blocked by the Free/Hobby build-rate limit.
- **P0 remains open:** rerun the full migration apply and exact-head CI on the current PR head, then independently verify the positive and negative approval controls and AAL1/AAL2 boundary in an isolated database. No production migration or certification run has been performed.

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| P0 | River Ways platform-admin MFA and authorization | Code and targeted security tests implemented; approval fixture repaired and its JWT test claims isolated. Current-head verification pending. | Restore exact-head CI evidence and complete isolated DB validation. |
| P1 | FND-001 — Foundry charter | Implemented; independent review pending. | Obtain independent review after P0 evidence is green. |
| P1 | FND-002 — security/capability audit | Partial; branch-protection required checks and wider E2E side-effect audit open. | Complete repository governance and test-side-effect review. |
| P1 | FND-003 — Preview isolation | Guard implemented; fresh Preview blocked by Free/Hobby quota. | Retry only when quota allows; no upgrade. |
| P1 | FND-004 — feature workspace | Initial workbench and templates implemented; exact-head verification pending. | Verify workbench access and behavior at the current candidate. |
| P1 | FND-005 — risk-based testing | Strategy documented; independent review/workflow mapping open. | Tie each risk class to executable, mandatory evidence. |
| P1 | FND-006 — release certification | MFA-aware script/template implemented; isolated certification and workflow integration open. | Validate AAL2 and cleanup against disposable isolated identities. |
| P1 | FND-007 — Engineering Control Room | Initial read-only navigation surface implemented; live evidence ingestion open. | Design evidence freshness, source, SHA, and status contract before implementation. |


## 18. MFA certification session assurance — 2026-12-30

- Hardened `scripts/governance/production_certification.py` so successful TOTP verification is not treated as AAL2 solely because the Auth endpoint returned HTTP 200.
- The certification probe now reads the Auth-issued access-token claims and requires `aal=aal2`, a non-empty pre-MFA subject, and an unchanged subject in the elevated token. This is a claim assertion only; it does not locally validate JWT signatures. Supabase Auth remains responsible for validating the token on protected requests.
- Changes: `900e3536f080f6153685de317a9ee2b24ee9f0ef` and `75ee284e90cad7b4457bdb2637aa0c1259d4cbb7`.
- Verification boundary: commit diffs were inspected. No live Supabase authentication, disposable identity creation, production certification, or isolated database test was run. Current-head GitHub Actions runs are not visible for either `pull_request` or `push`; Vercel Free/Hobby remains blocked by its build-rate limit. This code change is implemented, not yet CI-verified or certified.
- **P0 remains open:** obtain exact-head CI evidence, run the isolated database positive/negative controls, and validate real Supabase AAL1→AAL2 behavior with disposable identities under controlled cleanup.



## 19. MFA response parsing hardening — 2026-12-30

- Hardened `verify_totp_factor` against malformed challenge/verification JSON, non-object response bodies, missing/non-string challenge IDs, missing/non-string elevated tokens, and invalid TOTP secrets.
- These malformed provider responses now return explicit fail-closed status strings rather than raising uncaught attribute/type errors or proceeding with an invalid challenge payload.
- Change: `342c360ee0298b93044b15c1fb1e147bad72c5e5`.
- Verification boundary: source diff inspected. No Python test execution or live Auth call has been performed; exact-head Actions evidence remains outstanding. This is implemented, not yet verified/certified.
- P0 remains open pending exact-head CI, isolated PostgreSQL role tests, and real isolated Supabase AAL1→AAL2 validation.



## 20. MFA regression suite aligned to the certification contract — 2026-12-30

- Replaced the stale placeholder-token success fixture in `tests/security/test_production_certification_mfa.py`. The test now builds JWT-shaped Auth response fixtures with explicit claims and requires both `aal=aal2` and the same non-empty subject across pre- and post-MFA sessions.
- Added negative cases for AAL1 after verification, subject mismatch, missing pre-MFA subject, malformed challenge JSON/non-object/missing or non-string challenge ID, invalid TOTP secret, malformed verification JSON/non-object/missing or non-string access token, and non-successful challenge/verification HTTP responses.
- Retained the existing disposable-identity cleanup tests for deactivation, retry after transient failure, and reported cleanup failure. The RFC 6238 reference-vector and whitespace-normalization tests remain.
- Commits: `18721774d5d7d9333b93d181daaf411dff7a279a` (AAL2/subject and malformed-response regressions), `eb1f6facc2560b210eae9b8d9b58202925713613` (cleanup regression retention).
- Verification boundary: GitHub commit diffs and the resulting test file were inspected. No test execution or exact-head Actions run is yet visible for these commits. The only reported commit status remains Vercel Free/Hobby build-rate-limit failure; it is not a Python test result. No paid-plan upgrade was made.
- **P0 remains open:** run the Python security suite and full exact-head CI; then validate service-role positive/negative controls and real isolated Supabase AAL1→AAL2 behavior. Do not apply the migration to production or certify the release based on source tests alone.


## 21. TOTP secret input validation — 2026-12-30

- Hardened `totp_code` to reject non-text, empty, whitespace-only, and empty-decoded secrets before HMAC generation. This prevents an empty configured secret from silently generating deterministic one-time codes.
- Added regression cases for empty, whitespace-only, non-string, and empty-secret verification paths.
- Commits: `5f77dc52b02eedf3ce6af97d00de92e51d1d551d` (fail-closed TOTP secret validation), `1aa816fdb253d8238c3d7801d13853e5d7bd34a2` (regressions).
- Source diffs and resulting files inspected. Tests have not yet been executed; current-head Actions evidence remains pending. Keep P0 open until exact-head CI and isolated live MFA certification pass.


## 22. Exact-tree CI trigger bridge — 2026-12-30

- The canonical CI workflow's push trigger is restricted to `main`, `develop`, and two explicit diagnostic branch families; the Foundry feature branch is not in that push allowlist. Pull-request event runs for recent Foundry commits were not visible through the connected Actions status surface.
- Created a temporary validation branch from the exact Foundry tree using the existing `security/staff-tenant-identity-guard-*` push trigger family. This is a CI trigger bridge only; it does not bypass checks, alter runtime code, or authorize deployment.
- The same fast-forward commit is carried back to the Foundry PR head so the tested tree remains the proposed tree. Do not treat a diagnostic-branch result as a substitute for checking the resulting PR head's run and statuses.


## 23. Malformed Auth provisioning response hardening — 2026-12-30

- Disposable user provisioning now requires an object response with a non-empty string user ID. Password authentication requires an object response with a non-empty string access token.
- TOTP enrollment now requires object-shaped factor and TOTP details plus non-empty string factor ID and secret. Dedicated verified-factor selection ignores malformed entries and accepts only non-empty string IDs.
- Added regression coverage for array-shaped provisioning, authentication, and enrollment responses. These provider-response failures now return explicit blocked statuses rather than escaping as attribute errors.
- Commits: `d1a86794b05135b067a76e4a63355ca32ed407c5` (fail-closed response parsing), `4ae8631f3ae50dd722a93d4c4c82715a74f0df61` (regressions).
- Exact-head test execution remains pending. Do not mark P0 certified until CI, database role controls, and isolated live AAL2 certification all pass.


## 24. Validation branch execution record — 2026-12-30

- The validation branch is a fast-forward mirror of the Foundry PR head, with no divergent application code. Its sole purpose is to match the repository's explicit diagnostic push-trigger allowlist for the canonical CI workflow.
- The PR branch remains the source of truth. Any CI result must be checked against the exact tree SHA, and the validation mirror must not be used to bypass PR review or release controls.


## 25. Ambiguous disposable-identity provisioning is now a cleanup blocker — 2026-12-30

- A failed or malformed Auth user-creation response can be ambiguous: the server may have committed user creation even if the client receives a timeout, 5xx, or unusable response body. With no confirmed user ID, the certification script cannot safely target deletion or operator deactivation.
- Added an explicit `TEMP_PROVISIONING_UNCERTAIN` state. It is set before the create request, cleared only for a definitive 4xx rejection or after a valid non-empty user ID is received, and cleared after successful cleanup. If the outcome remains ambiguous, cleanup returns a blocking error and `main()` rewrites any otherwise successful report to BLOCKED and exits nonzero.
- Added tests for malformed success responses and server-error/ambiguous creation outcomes, asserting that manual reconciliation is reported rather than silently treating cleanup as complete.
- Commits: `20ab516d8465db050c9728f271446ff830e53b3a` (ambiguity state and cleanup blocker), `ee0aa77f17541f012ca47f89ed4f95375ac2d514` (regressions).
- This is a fail-closed safeguard, not an automated orphan-recovery process. Do not list Auth users broadly or delete an identity without a confirmed ID. Exact-head CI and isolated certification remain pending.


## 26. Certification cleanup exit-code regression — 2026-12-30

- Added an explicit `main()` regression proving that an otherwise successful certification run cannot exit zero when disposable-identity cleanup reports an unresolved deactivation/deletion problem.
- The test starts with a PASS report, simulates successful probes followed by a cleanup failure, and asserts that the process raises `SystemExit(1)` and rewrites the report verdict to BLOCKED with the cleanup error preserved.
- Test file now contains 22 `test_*` cases spanning RFC TOTP, JWT claim parsing, AAL2/same-subject enforcement, malformed provider responses, ambiguous provisioning, cleanup retries, and cleanup-failure exit behavior.
- Commit: `7aa277f7a8b9ca973ff84c16cfabc3caf906692e`.
- Verification boundary: file content and insertion were inspected. This is not a test pass; exact-head Actions execution and isolated live certification remain required.


## 27. Malformed dedicated MFA-factor collection hardening — 2026-12-30

- Source review found that a malformed but successful Auth response with `totp: null` or a non-list factor collection could raise an uncaught `TypeError` while selecting the dedicated certification identity's verified factor.
- Updated `authenticate_admin` to accept only a list of TOTP factors and fail closed for malformed collection shapes.
- Added regression coverage for null, numeric, object, and top-level non-object factor collections; each must return the explicit “no verified TOTP factor” blocked status without an uncaught exception.
- The source and regression-test changes are included in the PR branch tree at `f09c71b44845c455f4a02d1ae3fa28ba9fa1bca6`; the test-file update commit is `e22ab0f85e347e69c60b240d76d3ebb00a0db85c`.
- Verification boundary: source patch and test content inspected; no test run yet. Exact-head CI and isolated Auth certification remain required.


## 28. CI coverage gap closed — approval business-scope authorization — 2026-12-30

- The exact-head migration job passed, but log inspection showed it did not invoke `tests/database/47_approval_business_scope.sql`. This left the earlier `leave_types.code` fixture repair outside the current automated database job.
- Added an explicit `Approval business-scope authorization` step to `.github/workflows/ci.yml` after the public booking/table privilege boundary check.
- The regression exercises target-business manager approval, balance updates, and cross-business denial for leave and expense claims.
- Commit: `c0ffb2c46647244db4dfda15ae8fd45a176d8da4`.
- Verification boundary: workflow diff inspected; the new CI step has not yet executed. The prior database migration job passing does not count as validation of test 47.
- Next: rerun exact-head CI and confirm this step passes. Keep the approval authorization register open until then.
