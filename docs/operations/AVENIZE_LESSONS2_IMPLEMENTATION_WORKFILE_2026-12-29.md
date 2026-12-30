# Building Avenize — Lessons 2 implementation workfile
**Control branch:** `lessons2/approval-event-workflow-integration-20261229-r2`
**Base:** `666ad9bbba6c1fe3f17b78e4c80caa97fac40fed` (latest integration head at branch creation)
**Purpose:** Adapt proven external workspace patterns to Avenize's existing architecture. This is an implementation workfile, not a claim of completed verification or release.

## Operating rule
For each capability: identify the outcome; map Avenize's actual entry points/data contracts; isolate the gap; implement the smallest safe change; add negative and tenant-security controls; run exact-head checks; independently validate. Do not create a parallel engine where Avenize already has a canonical one.

## Seven capability workstreams
| Order | Capability | Existing Avenize foundation | Next work |
|---:|---|---|---|
| 1 | Workflow and approval integration | `approvals`, `approval_actions`, `approval_templates`, `approval_rules`, `approval_requests` view, `enforce_approval`, `start_approval_protocol`, `avenize_workflow_executions`, `enqueue_avenize_workflow` | Repair active approval decision path; then connect approved decisions to durable workflows without duplicating engines. |
| 2 | Event reliability and traceability | `business_events`, `business_event_handlers`, `emit_business_event`, `process_business_event`, `avenize_workflow_executions` | Preserve advisory-lock/idempotency guard and extend journey tests to durable business outcomes, retry and replay. |
| 3 | Resource-level authorization | RLS, `get_current_staff()`, `has_business_role()`, tenant RPC guards, table ACL closures | Map user-facing resource actions to exact business + row ownership + role; test owner-in-A/ordinary-member-in-B and cross-business negatives. |
| 4 | Business intelligence and connected knowledge | `business_metrics`, analytics events, entity relationships, freshness views, knowledge/resource surfaces | Establish canonical source, freshness, lineage and access contracts before adding retrieval or summarization. |
| 5 | Capability and module contracts | Production contract generator, schema/RPC/trigger manifests, module registry and feature gates | Make module availability and required dependencies machine-checkable; distinguish installed, enabled, entitled and usable. |
| 6 | Governed AI actions | Sarah action runs/approvals, action protocol, capability authorities, guardrails and audit logs | Reuse server-side request → approval → execution → evidence lifecycle; never trust browser-supplied approval flags. |
| 7 | Cross-module business journeys | CRM, projects, finance, people, inventory, workflows, events and entity graph | Add self-isolating persisted-outcome tests that prove one business action creates the correct downstream state and no cross-tenant side effects. |

## P0 finding — active Approvals page writes are not atomic
Source inspection found:
- `src/pages/Approvals.tsx` reads `approval_requests` and makes decision writes from the browser.
- Approve inserts `approval_actions` and separately updates `approval_requests`; failure between requests can leave an orphan action.
- Reject updates `approval_requests` first and inserts `approval_actions` second; failure can leave a rejected request without its audit action.
- `approval_requests` is a security-barrier view joining `approvals` and `staff` (migration `20260903150000_production_contract_reconciliation.sql`). The canonical mutation table is `public.approvals`.
- `approval_actions.approval_id` references `approvals.id`. Do not write `approval_decisions` for this flow; that table belongs to requisitions and references `requisitions`.
- `src/lib/approvalWorkflow.ts` is not the active page write path; `Approvals.tsx` imports its type/labels. The page's direct writes are the repair target.
- Existing `enforce_approval`, `can_act_on_approval` and final-status trigger are retained as the authority/tenant backstops.

### Fix delivered in this branch
1. Add authenticated `decide_approval(p_approval_id, p_action, p_comment)` RPC.
2. Resolve actor from `auth.uid()` and the exact `get_current_staff()` membership for the approval business; no browser-supplied approver ID.
3. Lock the canonical approval row with `FOR UPDATE`; reject missing, cross-business, non-pending and invalid decisions.
4. Apply existing approval enforcement; preserve final-status trigger.
5. Insert `approval_actions` and update `approvals.status/current_step` in one transaction, using `total_steps`.
6. Route Approvals page approve/reject through the RPC. Protocol orchestration follows the committed decision.
7. Add frontend source-contract test and database RPC privilege/contract test; wire DB test into CI.

### Required validation still outstanding
Fresh PostgreSQL migration replay; actual SQL regression execution; frontend unit tests; typecheck/lint/build; deterministic generator rerun; independent review of transaction, tenant, authority and separation-of-duties behavior. Runtime journey and two-session concurrency fixtures are now authored, but execution remains required before certification.

## Existing reliability work to preserve
- `supabase/migrations/zzzzzzzzz_event_bus_duplicate_processing_guard.sql` serializes event processing by event ID with a transaction-scoped advisory lock and processed-state recheck.
- `tests/database/14_event_bus_duplicate_processing.sql` checks settled-event idempotency, retry after handler failure and end-to-end deduplication.
- `tests/database/15_event_bus_concurrent_dispatch.sh` uses two PostgreSQL sessions to verify one handler invocation under overlap.
- `src/lib/businessEventBus.ts` has no discovered application consumer in the inspected tree. Treat it as a local observer/test utility unless a real caller is found; do not route durable business effects through it.

## Safety and integration constraints
Preserve the existing master integration, Ads Gate, rebranding, SEO and payment PRs. No blind merge, migration-history rewrite, generated-manifest hand edit, production DB/customer-data change, live payment, secret/DNS change or production release. River Ways platform administration remains separate from customer roles. Vercel remains Free/Hobby. Statuses remain distinct: implemented ≠ tested ≠ verified ≠ independently validated ≠ certified ≠ released.

## Current status
- Source mapping/P0 diagnosis: **source-readback complete**.
- Atomic approval RPC, UI integration and contract regressions: **implemented in branch; not yet runtime-verified**.
- Remaining six capability streams: **mapped; implementation open**.
- Production: **NO-GO**.


## Approval security and reliability hardening — 2026-12-29
- Rejection uses `can_approve` plus `check_separation_of_duties(..., 'reject')`; it does not misapply the approval-only enforcement helper.
- Both decision and protocol RPCs derive the active actor from `auth.uid()` and fail closed for ambiguous membership. The protocol RPC also requires the same-business approval to be in `approved` state and validates the supplied initiator against the authenticated staff identity.
- The Approvals page checks resolved read errors and exposes a retry message instead of silently displaying an empty queue.
- The CI SQL contract checks RPC privileges and source contract clauses. It does not yet prove actual runtime writes, rollback, race behavior or cross-tenant denial. Those journeys remain open and are required before certification.


## Runtime approval journeys added — 2026-12-29
- Added `tests/database/49_atomic_approval_decision_runtime.sql` and wired it after the static contract check in CI.
- Intended runtime cases: final approve, reject, two-step progression, cross-tenant denial with no side effect, forged protocol initiator denial, and insufficient-authority final approval rolling back both the inserted audit action and canonical status.
- These are test cases authored, not yet executed or passed. The exact-head workflow has not yet returned an Actions run. A true two-session concurrency test remains outstanding.
- RPC now normalizes null/zero step boundaries and explicitly rejects null actions. Approval queue read failures now render a retryable error state.


## Concurrent approval decision race regression — 2026-12-29
- Added `tests/database/50_atomic_approval_decision_concurrency.sh`, wired into the database CI job. It races two authenticated sessions on the same approval while session A holds the transaction open after its decision RPC returns.
- Expected invariant: session A commits once; session B waits, then receives the non-pending decision error; the final database state contains one approval action and one approved status.
- The harness is authored and now corrected: the psql shell escape before the row-lock marker is exactly one backslash. It is not yet executed. Previous checks on `2aae325f...` are not exact-head evidence; await the current-head migration job and the shell harness result before claiming validation.


## Generated contract reconciliation blocker — 2026-12-29
- Contract generator run `52508500389` passed canonical frontend-reference coverage but failed the committed-artifact check. It detects the new `decide_approval` RPC and shifts `start_approval_protocol` to the final-order migration. Schema manifest removes `approval_actions` from frontend-referenced tables because the page no longer writes it directly.
- RPC manifest diff includes 40 existing security-sensitive classification flips. The generated output has been downloaded for review. Do not hand-edit JSON or commit broad classification changes without reviewing the generator's classification semantics and every security downgrade/upgrade.
- Generated artifacts remain uncommitted; deterministic contract gate is open. Migration-test rerun is queued. This is a real integration blocker, not a pass.


## Exact-head correction and current verification — 2026-12-29

- Approval runtime psql directive corrected in commit `1ebc225f`; the separate concurrency harness shell escape corrected in a branch commit immediately preceding `2d723297`. The committed harness now contains exactly one backslash in `\! touch "$ready_file"`, which is necessary for the psql row-lock-held handshake.
- Security classifier source now uses exact operation names rather than broad generic notification/webhook/payment/subscription substrings. The 11 test-driven operations are explicitly security-sensitive.
- `production_contract.json` and `rpc-manifest.json` were reconciled for the same 11 operations. Readback verified all 11 as security-sensitive in both manifests, and non-repairable in the production contract. This is source-derived artifact reconciliation; a fresh deterministic generator execution is still required.
- Current PR base moved to `7084aaa5b8297f549c6fae87afef2e10d0903a7a`; current branch head at this checkpoint is `6ddd9f6f6bc8bce2098047d71aa0ab962ca9ed63`, 106 commits ahead / 0 behind. PR #1203 remains open and draft.
- Exact-head workflow runs now exist: CI `52534696224`, Schema Drift `52534696260`, Brand Constitution `52534696256`, Performance `52534696283`, Cloudflare PR Preview `52534696393`. At the latest poll all executable jobs remained queued; Preview and cleanup were skipped because preview is disabled. Queued is not pass.
- Next: wait for and inspect exact-head migration-test, contract-manifest, security/manifest, Type Check, Unit Tests, Lint, UX and Performance results; fix any actual failures; rerun canonical generators and require deterministic no-diff; then obtain independent review. No merge or certification. Production remains NO-GO.


## Retry-worker lock-order defect and correction — 2026-12-29

- Source review found a real concurrency defect in the approval retry worker: it selected due events with `FOR UPDATE SKIP LOCKED` and then called `process_business_event()`, while direct dispatch acquires the per-event advisory lock before updating the event row. This inverted lock order could deadlock under overlap.
- Added forward-only migration `supabase/migrations/zzzzzzzzzz_event_bus_retry_worker_lock_order.sql`. Candidate discovery is now lock-free; each candidate acquires the same per-event advisory lock first, then locks and revalidates the row before dispatch. This aligns the worker with direct dispatch and prevents processing stale/recovered candidates.
- Added `tests/security/test_event_retry_lock_order.py` to guard lock acquisition order and post-wait revalidation in CI. The initial regex matcher was corrected in commit `3e98f63f`; test execution is still pending.
- Implementation commits: `5cffdcc1` (migration), `bf0a1588` (regression test), `3e98f63f` (test matcher correction). Current head must be refreshed from PR #1203 before using these abbreviated SHAs as a checkpoint.
- This is an identified-and-patched source defect, not yet runtime verified. Required next: exact-head CI and migration replay; add/execute a true worker-vs-direct-dispatch overlap test; re-run Journey 4; inspect all exact-head results.
- No production migration, database mutation, release, or merge was performed.


## Approvals page membership and history correction — 2026-12-29

Fresh source readback against the canonical `AuthContext` found two user-facing defects in the active page after the atomic decision integration:

- If `staff` was absent, `loadApprovals()` returned without clearing its loading state. The page could remain on an indefinite spinner for a user who had no active business membership or whose membership resolution had failed.
- `filterStatus` was initialized permanently to `pending`, had no setter or UI control, and was used to filter every history row out. The Recent History section therefore never showed real history.

Corrections committed to this branch:

- `f9d9f21` — page now consumes AuthContext's `loading`, `staffChecked`, and canonical `membership` state; distinguishes auth/membership resolution from queue loading; presents explicit onboarding-required, deactivated, or membership-error feedback instead of an endless spinner; clears stale queue state when no usable membership exists.
- `54f58fe` — removes the permanently-pending history filter so recent approved/rejected records are visible, still respecting the existing type filter; adds frontend source-contract regressions for both defects.

Readback after the commits confirms both source changes and both tests are present. This is **implemented**, not yet test-passed.

Exact-head checks for `54f58feadca8e292c59629d41a53ed2df323cc2f`:
- CI: `52543469106` — all 15 jobs queued at last poll, including Type Check, Unit Tests, Lint, Edge Functions Type Check, Python Security/Manifest Tests, and Migrations Apply Clean.
- Schema Drift: `52543468974` — all seven jobs queued, including contract-manifest and migration-test.
- Brand Constitution: `52543469163` queued.
- Launch Performance: `52543469129` queued.
- Cloudflare PR preview: `preview-disabled` queued; actual preview and cleanup skipped by repository configuration.
- Vercel READY evidence in the PR comment is for the prior `3e5e860` head, before these two UI commits. Do not carry it forward as current-head Preview evidence until a deployment for `54f58fe` is confirmed.

Next: inspect exact-head CI and migration results; resolve any observed source/test failures; run the approval runtime and true two-session race; verify generated contract artifacts deterministically; then perform independent authorization and browser review. PR #1203 remains draft/open. No production migration, customer data, live approval, payment, DNS, paid Vercel upgrade, or production release. Production remains **NO-GO**.


## Exact-head CI cancellation correction — 2026-12-29

A fresh poll of code head `54f58fe` showed GitHub had cancelled Type Check, Build, E2E, UI Contract and UX Gate while other jobs remained queued. Source inspection found the cause: the four active PR workflows used branch/ref or PR-number concurrency groups with `cancel-in-progress: true`. Moving the branch could cancel the evidence run being used to certify the prior code head.

Corrected and read back on this branch:

- `e6da606b` — `.github/workflows/ci.yml`
- `2bce206b` — `.github/workflows/schema-drift.yml`
- `2c01af92` — `.github/workflows/brand-constitution.yml`
- `0a363d25` — `.github/workflows/launch-performance.yml`

Each now keys concurrency by event type plus the exact PR head SHA (or push SHA) and sets `cancel-in-progress: false`. These changes preserve independent evidence runs; they do not skip, relax or alter test assertions.

Exact-head runs for code/workflow head `0a363d25e352b85c38ae33b5e4541af5c33a546f`:
- CI `52543856296` — 15 jobs queued.
- Schema Drift `52543856219` — 7 jobs queued.
- Brand Constitution `52543856335` — queued.
- Launch Performance `52543856369` — queued.
- Cloudflare PR Preview `52543856267` — preview-disabled job queued; preview/cleanup skipped by configuration.

Readback confirms all four workflow files now have exact-head concurrency and cancellation disabled. No job on this head is yet a pass. The Vercel READY comment still references the earlier `3e5e860` code head; a matching deployment for the later UI/workflow changes is not yet evidenced. PR #1203 remains draft/open and production remains **NO-GO**.


## Retry-worker versus direct-dispatch concurrency regression — 2026-12-29

The earlier retry-worker lock-order correction had a static source test, but no true overlap test proving the worker and direct dispatcher cannot deadlock. Added a third scenario to the existing two-session event-bus harness, which is already executed by the Schema Drift migration-test job:

- `08751b4d` — adds a real two-session race: session A holds the per-event advisory lock and then updates/recoveries the event; session B invokes the actual service-role `retry_failed_approval_events(1)` worker while A holds the lock.
- `3d073585` — corrects and verifies the psql shell escapes and command-array expansion in the new harness.
- Expected result: B waits on the advisory lock without first holding the event row; A commits its recovery; B then acquires the lock, revalidates the event, skips the now-recovered row and returns 0. The old row-lock-first implementation would form the deadlock cycle and fail this test.
- The harness verifies B's actual PostgreSQL wait event is `advisory`, requires A to commit successfully, requires the worker to return 0, and checks the persisted event is recovered. A cleanup trap removes the test event and terminates leftover sessions on failure.

Source readback at `3d073585021ec6d038b318f2cf7a4e3d1f909213` confirms the third case, one psql shell escape, and correct `PSQL_ARR` expansion. It is **authored, not yet executed**.

Exact-head Actions on `3d073585`:
- CI `52544303941` — 15 jobs queued.
- Schema Drift `52544303956` — 7 jobs queued; its `migration-test` job executes `tests/database/15_event_bus_concurrent_dispatch.sh`, including the new overlap case.
- Brand Constitution `52544303962` queued.
- Launch Performance `52544303926` queued.
- Cloudflare PR Preview `52544303929` queued, with actual preview/cleanup disabled by configuration.

The exact-head concurrency workflow correction is now present, so these runs should remain independently observable as the branch moves. No result is yet a pass. PR #1203 remains draft/open; production remains **NO-GO**.


## Bounded retry schedule assertions strengthened — 2026-12-29

Extended the event-bus SQL regression in `tests/database/14_event_bus_duplicate_processing.sql` to assert the actual retry schedule rather than merely checking that a retry timestamp exists:

- Initial handler failure must schedule approximately 5 minutes (4–6 minute tolerance).
- First failed retry must schedule approximately 10 minutes (9–11 minute tolerance).
- Second failed retry must schedule approximately 20 minutes (19–21 minute tolerance).
- Third failed retry must set `dead_lettered = true` and clear `next_retry_at`.

Commit: `1bf0e8c6`. Readback confirms all four assertions are present. The existing test already proves four handler attempts (initial + three retries), retry-count persistence and operator recovery from the dead-letter state. The new assertions are authored, not yet executed.

Latest code head: `1bf0e8c6daf6cfe454332c3899fdc673925c3539`. GitHub has not returned an exact-head Actions run yet. The immediately preceding code head `3d073585` had CI `52544303941`, Schema Drift `52544303956`, Brand `52544303962` and Performance `52544303926` all queued at the latest poll; no pass is carried forward to the newer test commit.


## Worker/dispatcher overlap harness made deterministic — 2026-12-29

A final source review of the new shell race found two harness-level risks before execution:

- A fixed sleep could allow a slow CI runner to miss the overlap window. Replaced it with a database-side handshake: session A retains the advisory lock until it observes session B actively waiting on that exact PostgreSQL advisory lock.
- The SQL dollar-quote tag inside an unquoted shell heredoc needed escaping to survive shell expansion. Corrected the tag while preserving the single psql `\! touch` marker and Bash `${PSQL_ARR[@]}` expansion.

Commits:
- `9ab535e6` — replace timing-only sleep with the actual advisory-wait handshake.
- `2e6d6c35` — escape SQL dollar quotes through the shell heredoc.

Readback at `2e6d6c35972bac5aab41ff18dbbb2338d91b6ca4` confirms the database-side handshake, escaped dollar tag and psql marker. The test now proves actual overlap instead of assuming a fixed delay. It remains **not yet executed**.

Latest exact-head runs on `2e6d6c35`:
- Schema Drift `52544857189` — 7 jobs queued, including migration-test.
- CI `52544857407` — 15 jobs queued.
- Brand Constitution `52544857346` queued.
- Launch Performance `52544857299` queued.
- Cloudflare Preview `52544857339` pending; actual preview/cleanup remain disabled.

No test pass is established. The latest source candidate is `2e6d6c35`; PR #1203 remains draft/open, and production remains **NO-GO**.


## KPI refresh JWT boundary and integration reconciliation — 2026-12-29

The master integration branch advanced seven commits beyond the PR base. A scoped compare showed four changed files: the production-contract generator, its classification tests, the KPI refresh function's final-order migration, and the service-role RPC claim-guard test. Those four changes have now been selectively reconciled into this branch; the branch histories have not been blindly merged.

Ported changes:

- `cb0e5204` — contract generation now fails closed if the existing production contract is malformed. It validates the object array, each object, and required kind/name fields for previously protected entries; it catches `ValueError` during prior-manifest loading.
- `aff539d3` — adds canonical contract-path and malformed-prior-contract regression tests.
- `c927691f` — adds a subject-only JWT negative control to `tests/database/18_service_role_rpc_claim_guards.sql`.
- `0102cb4f` — ports the forward-only final-order `refresh_business_metrics` authorization migration. The missing role comparison is normalized with `COALESCE(..., false)`; non-service browser callers must prove active same-business staff membership. Trusted empty-claims internal database sessions are explicitly bounded to `postgres`, `supabase_admin`, or `service_role`. The replacement pins its search path.

Review checks:
- The new KPI migration is now the lexically last migration on this branch, after the existing link-entities and approval migrations.
- Compared the metric-calculation loop in the new migration with the existing `refresh_business_metrics` definition in `zz_rpc_tenant_guards_closure.sql`: the complete loop body is byte-identical (10,541 characters). The new migration changes the caller guard and pins the function search path; it does not rewrite metric calculations.
- Readback confirms the `COALESCE` role guard, same-business membership check, subject-only JWT regression, malformed-manifest tests, and fail-closed generator.
- Existing `production_contract.json` and `rpc-manifest.json` still identify the earlier KPI function migration. Canonical regeneration must update the provenance to the new final-order migration while retaining its already-protected security classification. Do not hand-edit these generated artifacts.

Current source head: `0102cb4f46ffeb7de6064d59a241f9a668f0a3bd`. The seven-commit integration delta is now source-reconciled, but PR #1203 remains 159 commits ahead / 7 behind until a controlled merge. GitHub has not yet returned an Actions run for `0102cb4f`; the two Cloudflare Workers external checks report failure and are not being counted as source CI or Vercel Preview evidence. The previous Vercel READY comment still belongs to pre-fix head `3e5e860`.

Next: exact-head clean migration replay, subject-only KPI guard runtime test, approval/event worker overlap tests, malformed-manifest Python tests, canonical manifest regeneration and diff review, then decide whether to merge the reconciled integration delta. No production migration, customer-data change, payment, DNS, paid Vercel upgrade or release. Production remains **NO-GO**.


## KPI subject-only member positive control and runner allocation — 2026-12-29

Strengthened `tests/database/18_service_role_rpc_claim_guards.sql` in commit `5a1e0798`:

- Adds transaction-scoped organization, business, auth user and active staff fixtures.
- Proves a subject-only JWT for a non-member receives no KPI rows.
- Proves the same subject-only member receives no KPI rows for a different business.
- Proves that member can refresh metrics for their own business.
- All fixture mutations remain inside the test transaction and roll back.

Readback at `5a1e0798e04bfa2f8d5e5e0be2bf043da29bd417` confirms the fixture and all three authorization assertions. This is authored, not yet executed.

Runner/evidence status:
- No Actions run has been returned for the new code head `5a1e0798`.
- The latest available CI run `52544955356` is on earlier head `beaf0283`; its queued jobs report `runner_id=0` and no runner name. This proves no hosted runner was assigned to those jobs, but does not by itself prove the exact billing/quota cause.
- The current source head therefore has no clean migration replay, SQL runtime result, Python manifest test, or browser/UX pass. Older queued jobs are not carried forward as passes.
- Cloudflare Workers checks are separate provider checks; no Cloudflare production action is authorized. Vercel Preview evidence remains stale at `3e5e860`.

Next: restore an executable exact-head Actions path without weakening checks; then run clean migrations, the KPI subject-only positive/negative tests, approval runtime, decision concurrency and retry-worker/dispatcher overlap. Canonical contract regeneration and independent review remain required. Production remains **NO-GO**.


## Approval decision concurrency harness made deterministic — 2026-12-29

A final review found the two-session approval race test still used a fixed eight-second sleep to keep session A's transaction open. Replaced the timing assumption in commit `260a48c5`:

- Session A now holds the approval row lock until PostgreSQL confirms session B is actively waiting on the corresponding `transactionid` lock.
- The SQL dollar-quote tag is escaped through the unquoted shell heredoc.
- Session B's wait probe now checks the specific `transactionid` wait, not an arbitrary lock.
- The bounded handshake fails closed if the second session never reaches the real row-lock wait.

Readback at `260a48c56c9bf9636b804a49edbb567bc8caa41e` confirms the escaped `DO \$wait\$` block, exact psql marker and row-lock wait assertion. The harness remains authored, not executed. CI source readback confirms `tests/database/50_atomic_approval_decision_concurrency.sh` is invoked by the CI database job; `tests/database/15_event_bus_concurrent_dispatch.sh` is invoked by Schema Drift's migration-test job.

Latest source head: `260a48c56c9bf9636b804a49edbb567bc8caa41e`. No exact-head Actions run has been returned for the recent KPI/approval harness changes. The latest available CI run remains queued with `runner_id=0`; runner allocation is still unresolved. No current-head runtime or migration pass is claimed.


## Approval request view cross-tenant exposure closed at the database boundary — 2026-12-29

A resource-authorization audit found that `public.approval_requests` was created with `security_barrier=true` but not `security_invoker=true`. The page's `.eq('business_id', staff.business_id)` filter was client-side and therefore not a security boundary; the definer view could bypass the underlying `approvals` RLS policy.

Forward-only correction:

- Added final-order migration `z…z_approval_requests_invoker_rls_guard.sql` (140-character z prefix; lexically last on this branch).
- Added `public.current_user_can_view_approval(uuid)`, SECURITY DEFINER with pinned search_path. It recognizes active same-business owners/admins and current approvers through the canonical `can_approve` function, including its active authority/delegation and amount-limit checks.
- Added a permissive SELECT policy for current authority holders without widening visibility to every business member. Existing requester, prior-approver and owner/admin policies remain.
- Recreated `approval_requests` as both `security_barrier=true` and `security_invoker=true`, so the browser caller's underlying-table RLS is applied. Revoked PUBLIC/anon access and granted SELECT only to authenticated/service_role.
- Migration verifies view options, least-privilege grants and helper execution privilege.

Regression and CI wiring:

- Expanded `tests/database/34_rls_policy_closure.sql` to prove requester visibility, current authorized approver visibility, same-business ordinary-member denial, and cross-business denial; it also asserts both view options.
- Added the test to the GitHub CI database job (previously it was only in the local verification script).

Readback confirms the migration is lexically last, the view is invoker-secured, all four visibility cases are in the regression, and CI invokes test34. The changes are **implemented, not executed**; no migration/runtime result is claimed.

Current source head at implementation: `e9aa7f8837fee2697bb44bf0934431e463560d72`. GitHub has not returned an exact-head Actions run; the latest available run remains queued without a hosted runner assignment (`runner_id=0`). Vercel Preview evidence remains on older `3e5e860`; no current-head Preview or human browser verification is certified. Production remains **NO-GO**.


## Controlled integration sync completed — 2026-12-29

After reviewing the complete seven-commit integration delta (four files) and porting each change into the Lessons 2 tree, the branch was synchronized with the latest master integration:

- Merge commit: `5be591a38017f45544012207c4404b35114e20a7`.
- First parent: previous Lessons 2 branch tip `18646969625f9099b18126d0c9ffd27d6e76c01e`.
- Second parent: integration head `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`.
- The merge commit deliberately preserves the reviewed Lessons 2 tree: all four integration changes had already been ported and verified (KPI guard migration blob identical; generator validation, classification tests and subject-only JWT regression present). No source changes were discarded.
- GitHub now reports PR #1203 mergeable; comparison against current integration is 175 commits ahead / 0 behind. PR remains draft and unmerged.

Fresh exact-head workflows on merge commit `5be591a`:
- CI `52548220489` — 15 jobs queued.
- Schema Drift `52548220483` — 7 jobs queued, including contract-manifest and migration-test.
- Brand Constitution `52548220494` queued.
- Launch Performance `52548220534` queued.
- Cloudflare Preview `52548220550` — preview-disabled queued; preview and cleanup skipped by configuration.

No job has started yet; GitHub's job records show no runner assigned (`runner_id=null`). Therefore no migration, SQL runtime, Python manifest, type, lint, UX or performance result is a pass. The latest Vercel READY comment still belongs to older `3e5e860`; current-head Preview/browser evidence remains outstanding.

Next: wait for or restore runner allocation, then inspect the exact-head jobs; review generated contract changes from the KPI and approval-view migrations; fix observed failures; complete runtime authorization and both concurrency tests; independently validate the browser Preview. Production remains **NO-GO**.


## Current-head Preview and runner blockers — 2026-12-29 15:07 UTC

- Vercel deployment history for this branch shows READY deployments only for older SHAs (latest listed `ed1305f1`); none targets the reconciled current code head.
- An authorized Preview-only deployment attempt for merge commit `5be591a` was rejected with HTTP 402 `api-deployments-free-per-day`, retry after 24 hours. No paid plan upgrade or production target was requested or performed. The existing old Preview is not current-head evidence.
- GitHub Actions on `5be591a`: CI `52548220489`, Schema Drift `52548220483`, Brand `52548220494`, Performance `52548220534` remain queued. GitHub job records show `runner_id=0` and no runner name. No hosted runner has started these jobs.
- The PR is mergeable and 175 ahead / 0 behind integration, but remains draft/unmerged. No source test, clean migration replay, runtime, manifest, browser or performance pass is certified on this head.

Next: retain the free-tier constraint; wait for Vercel quota reset and runner availability, or use an approved zero-cost runner path without weakening checks. Then inspect exact-head contract artifacts, migration replay, SQL authorization/concurrency tests, and Preview browser evidence. Production remains **NO-GO**.


## Exact-head execution snapshot — 2026-12-29 16:12 UTC

- PR #1203 is open/draft on `lessons2/approval-event-workflow-integration-20261229-r2`; exact branch head before this documentation-only refresh: `e0369e48814113db19d795fc4f1acbf4be2626f2`. GitHub reports mergeable; 179 commits, 33 changed files. The branch is four commits ahead of the controlled sync `5be591a38017f45544012207c4404b35114e20a7`; compare confirms those four commits modify only this workfile and the master register. No application source changed in those four commits.
- New exact-head PR workflows were returned for `e0369e4`: CI `52548526339` (15 jobs queued); Schema Drift `52548526459` (7 queued); Brand Constitution `52548526388` queued; Launch Performance `52548526457` queued; Cloudflare PR Preview `52548526446` queued with `preview-disabled`, while preview and cleanup are skipped by configuration.
- Job inspection confirms every executable job remains queued; none has started. No migration, SQL runtime, Python manifest, type, lint, UI/UX, design, pricing, or performance pass is established. Skipped Preview is not Preview evidence.
- Source readback at this exact head confirms test34 includes the requester, current authorized approver, ordinary same-business member denial, cross-business denial, and both view options; test49 retains the psql fail-fast directive and runtime approval journeys; test50 retains the PostgreSQL transactionid-lock handshake; the manifest generator and generated JSON artifacts are present. These are source-readback observations only, not runtime validation.
- The canonical generated manifest state still requires deterministic generator execution and a source-derived diff review, especially the latest KPI refresh and approval_requests invoker-view definitions/provenance. Do not hand-edit generated artifacts or mark them certified without a clean no-diff regeneration.
- Immediate order: (1) secure a real zero-cost execution path for exact-head GitHub checks without weakening gates; (2) execute clean migration replay and tests 18, 34, 49, 50 and event worker/dispatcher test15; (3) run Python security/manifest tests and deterministic contract/RPC generation; (4) complete frontend tests, typecheck, lint, build, UX/design/performance checks; (5) independent review of approval RPC, helper grants, view invoker semantics, tenant RLS and event retries; (6) current-head Preview and browser validation when Free/Hobby quota permits.
- Vercel Free/Hobby remains the only permitted deployment tier. The previous Preview attempt was blocked by the daily free deployment quota; no paid upgrade or production deployment. No production migration, customer-data mutation, live approval, payment, secret disclosure, DNS or production release.
- PR remains draft/open and unmerged. Production remains **NO-GO**.



## 2026-12-29 continuation — retry-worker lock-order defect fixed in source

- Inspected the executed Schema Drift migration-test log from run `52548526459`, job `162584437725`. The SQL event-bus guard completed all five checks, but the true-overlap shell harness failed at case 3: `retry worker did not wait on the dispatcher's per-event advisory lock`.
- Root cause confirmed in `retry_failed_approval_events(integer)`: its candidate query used `FOR UPDATE SKIP LOCKED` before calling `process_business_event()`. That acquires the event row lock before the dispatcher’s per-event advisory lock, reversing the required lock order and creating a deadlock window.
- Fixed the canonical function in `supabase/migrations/zzzzzzzzz_event_bus_duplicate_processing_guard.sql`: read candidate IDs without row locks; acquire the exact `hashtext('business_event'), hashtext(event_id::text)` advisory lock; revalidate due/error/processed/dead-letter state under `FOR UPDATE`; only then call the canonical dispatcher. A competing worker now waits on the advisory lock and rechecks the committed event state before processing.
- Fix commit: `9b159f3cb3c1671b0d31ee1ab325b4d1b28d21f6`. Readback of the committed migration confirms the new lock order. **The fix is implemented, not yet executed**; no test pass is claimed for this commit.
- The same earlier Schema Drift run exposed a design-constitution failure on merge candidate `1078acfee3b7a9db2f6fec1524efb1a8065672e8`. That candidate's `Approvals.tsx` contained six hardcoded `#111111` uses. The current PR branch file readback has zero hex literals and uses the existing `--av-*` tokens; do not reintroduce a cosmetic patch based on the stale merge-candidate snapshot. Re-run the design gate on the current source head.
- The contract-manifest job uploaded artifact `generated-contract-artifacts` (artifact ID `18157650477`) from source head `e0369e48814113db19d795fc4f1acbf4be2626f2`; its generator output differs from committed manifests. The artifact was downloaded for review. Reconcile all seven generated outputs from canonical generator output; do not hand-edit JSON or infer that the function-body-only fix changes manifest signatures.
- GitHub returned no new workflow runs for connector-created fix commit `9b159f3`. The previous failing run is evidence about its earlier merge candidate only, not a validation result for this fix. Current-head execution remains the next gate.
- PR #1203 remains draft/open/unmerged. No production migration, customer data, live approval, payment, secret, DNS, paid Vercel upgrade or production release. Production remains **NO-GO**.


## Correction — retry-worker lock-order diagnosis refined

- Further source inspection found a later canonical migration, `supabase/migrations/zzzzzzzzzz_event_bus_retry_worker_lock_order.sql`, already defines `retry_failed_approval_events(integer)` with the required advisory-lock-before-row-lock order. The earlier failed test therefore did **not** establish that the final function still had the old lock inversion.
- The true-overlap harness called the global retry worker with limit 1 but did not ensure its own fixture was the first due event in the worker's global ordered candidate scan. The observed immediate return value `1` is consistent with the worker claiming another pre-existing due event; the test then incorrectly concluded that its target was not waiting. This is the current leading test-isolation diagnosis, not yet runtime-proven.
- Reverted the redundant edit to the superseded earlier migration in commit `c0839e7511c73092c934fb40c27ad7b1a9c59a30`; the canonical later lock-order migration remains authoritative and unchanged.
- Corrected `tests/database/15_event_bus_concurrent_dispatch.sh` in commit `6d6c567e8e2bcd22b9cb5964553e5bb50a8274f8`: its target retry event now uses `'-infinity'::timestamptz` so it sorts before ordinary due fixtures in the bounded global scan. The test still requires the worker to block on the exact advisory lock, the dispatcher to commit, and the worker to revalidate/skip the recovered target.
- The updated test is **implemented, not executed**. The previous run's event-bus SQL assertions passed 5/5; the concurrency shell harness failed before the isolation correction. Re-run the migration-test job on the current exact head before accepting this diagnosis.
- Supersedes the preceding provisional note that identified the final retry worker as having the lock-order defect. No production release or certification is claimed.


## Approval audit writes restricted to the atomic RPC — 2026-12-29

A security review found that the legacy `approval_actions` INSERT policy accepted any active same-business member acting as themselves. Because approval visibility recognizes prior approvers, a member who knew an approval UUID could potentially self-insert an audit row and gain visibility to a request without holding approval authority. The new decision RPC did not by itself close this direct-table path.

Implemented on this branch:
- Migration `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_actions_rpc_only.sql` (commit `dd067dd706dad3edd5449b83dc036188bd269ebf`) revokes all direct table privileges from PUBLIC, anon and authenticated, then restores authenticated SELECT only. It drops the legacy INSERT/UPDATE policies and checks that authenticated retains RLS-filtered reads and EXECUTE on `decide_approval(uuid,text,text)`.
- `tests/database/34_rls_policy_closure.sql` (commit `c656a6c7183699409c0070dc2288bcda042862d4`) now verifies that requester, ordinary member, authorized approver, forged identity and cross-business caller cannot write audit rows directly; it also verifies a denied write does not grant approval visibility.
- `tests/database/48_atomic_approval_decision_contract.sql` (commit `be2b9a7fec30c3ed225c025a79e6de06c4f3834a`) checks the RPC-only write contract.
- `docs/domains/WORK.md` (commit `a93a39fa248eeaf57535586d124af3afb2e295e6`) now documents atomic decision/audit/event semantics and the read-only client table boundary.

Static readback confirms the migration and tests are present at their recorded commits. The frontend `Approvals.tsx` uses `decide_approval`; no direct insert call was found in that page. This does not yet establish that no other legacy database function writes `approval_actions`, nor does it establish runtime behavior.

Outstanding: clean ordered migration replay; test34/48/49/50 execution; exact-head CI; generated contract-manifest regeneration and diff; audit all legacy functions that write `approval_actions`; independent RLS/security review. Do not mark certified until those checks pass. Production remains **NO-GO**.


## Retry-worker overlap harness — deterministic candidate selection

- The prior test15 correction used `next_retry_at = '-infinity'`, but the retry worker orders candidates by `next_retry_at, id`. Other pre-existing due events with the same timestamp could still sort before the fixture UUID, so the target was not guaranteed to be selected within `LIMIT 1`.
- Updated `tests/database/15_event_bus_concurrent_dispatch.sh` in commit `63df93361ea8be2ad3a72a84bbfe8eeb8d0627a3`: use the minimum UUID (`00000000-0000-0000-0000-000000000000`) with the negative-infinity retry timestamp, and fail safely if that reserved fixture ID already exists rather than overwriting an unrelated event. Given the worker's `ORDER BY next_retry_at, id`, this makes the fixture the first due candidate.
- Exact-head source readback confirms the reserved-ID guard, minimum UUID, and lock-wait handshake are present. This is authored/source-readback evidence only; no shell or database execution has been performed for this commit. GitHub returned no workflow runs for the connector-created commit. Keep test15 open until the overlap test executes successfully on a clean database.
- PR #1203 remains draft/open/unmerged; no release or production actions.


## Approval concurrency fixture safety — 2026-12-30

A static safety review of `tests/database/50_atomic_approval_decision_concurrency.sh` found that its fixed fixture UUIDs were inserted with `ON CONFLICT DO NOTHING`, while the EXIT trap unconditionally deleted rows by those IDs/business. If a real or previous-run row collided, cleanup could delete data the test did not create.

Corrected in commits:
- `b12166fbc2178f2bff3ebee533923a8c7d831478` — added a fail-closed collision check.
- `427ef684bd08a122ef0308fd1cb04b3c52a9977f` — moved collision check and fixture inserts into one transaction protected by a transaction-scoped advisory lock, preventing two simultaneous test invocations from both passing preflight.
- `ac0755428deb2bc8df77fed50ae3eee0719116bb` — cleanup now runs only after fixture creation successfully commits. A failed preflight cannot trigger deletion of pre-existing rows.

Exact branch readback confirms the preflight, advisory lock, single setup transaction, and cleanup gate. This is source-level verification only; shell syntax, PostgreSQL execution and the two-session race remain untested. No workflow run was returned for exact head `ac0755428deb2bc8df77fed50ae3eee0719116bb`. Do not claim a pass. PR #1203 remains draft/open; production remains **NO-GO**.


## Controlled reconciliation of latest integration delta — 2026-12-30

Compared the integration branch at `4eb62a804007fccdcf871f44bdde6ddc921dfff2` with the last shared ancestor `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`. The 46-commit delta touched 12 paths. Reconciled source changes into this branch:

- Subsidiary creation now passes the active parent business ID from both `SubsidiarySwitcher` and `Subsidiaries` to the canonical `create_subsidiary` RPC.
- Reconciled the newer active-membership selection, multi-business ambiguity rejection, role/member-kind normalization and bounded invite expiry into `20261228231735_staff_identity_scope_guard.sql` and the final role-authorization closure.
- Added the three integration migrations for immutable staff/auth identity, verified staff-creation contexts and normalized bounded invites. Their filename ordering is 94/95/96 leading `z` characters respectively; the verified-context helper follows the identity guard and precedes invite normalization.
- Extended test16 with the integration's owner identity immutability, canonical onboarding, subsidiary-owner creation and invite normalization/expiry journeys while retaining this branch's retry/backoff/dead-letter coverage.
- Extended test18 with canonical onboarding/subsidiary/invite RPC privilege assertions while retaining the subject-only KPI same-business positive/negative controls.
- Reconciled the expanded historical-secret scanner fixture handling and regression cases. Retained the branch's quote-wrapper normalization as an additional narrow case.
- Deliberately retained the branch's exact operation-name security classifier rather than adopting the integration delta's broad generic substrings (e.g. `payment`, `notification`, `automation`). The branch already inspects all migration history for SECURITY DEFINER overloads and exact grants/search_path anchors; generic substrings would overclassify unrelated functions. Review this classification decision alongside generated manifest diffs.

Source reconciliation is complete for the identified 12-path delta, but Git ancestry remains diverged: PR branch is 210 commits ahead / 46 behind the current base, and GitHub reports mergeable=false. No merge commit was fabricated. The next step is a controlled ancestry sync after a final diff review, then deterministic contract/RPC manifest generation and exact-head execution. All newly reconciled tests and migrations are source-readback only, not runtime-verified. Production remains **NO-GO**.


### Lessons 2 — renewed integration drift and safety hold — 2026-12-30

- Re-read PR #1203 against its actual target branch `integration/avenize-master-workstream-20261228`. The target now resolves to `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4`; the common ancestor remains `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`.
- The target has advanced by 138 commits / 52 changed paths since that ancestor. The Lessons 2 branch is now 217 commits ahead / 138 behind and diverged; GitHub reports mergeable=false. This supersedes the earlier 46-commit / 12-path drift note.
- The newly discovered integration delta includes material security and platform changes, not merely documentation: River Ways operator roster/MFA enforcement, platform control-plane workflows, atomic Paystack/Paddle settlement and webhook/reconciliation changes, payment status constraints, strict edge JSON validation, public booking lockdown, privacy access/retention controls, Android activity hardening, and additional production safety tests.
- Shared-path readback confirms that some current target versions contain additional changes absent from this Lessons 2 branch. In particular, `tests/database/18_service_role_rpc_claim_guards.sql` now includes River Ways roster/MFA negative and positive controls; `tests/database/16_cross_module_journeys.sql` includes staff identity immutability and event failure/retry coverage; the secret scanner and security audit contain additional historical-fixture cases. These are not yet fully reconciled.
- The earlier 12-path reconciliation remains useful historical work but is not sufficient to declare current integration complete. Do not create a synthetic merge commit, overwrite shared files, or fast-forward the branch until all 52 changed paths and overlapping source/test/migration changes are reviewed and reconciled.
- Exact-head Actions lookup for the current Lessons 2 tip returned no runs. No CI/runtime pass, independent review, certification, ancestry sync or merge is claimed. PR #1203 remains draft/open. Production remains **NO-GO**.
- Ordered next work: (1) reconcile the new target delta, prioritizing platform roster/MFA authority and atomic payment settlement; (2) merge overlapping SQL journey/claim-guard tests without weakening Lessons 2 collision-safe fixtures; (3) reconcile secret scanning, contract generator and generated artifacts; (4) reconcile workflow/control-plane and privacy/booking changes; (5) perform a complete tree/diff and migration-order audit; (6) only then create a true two-parent ancestry sync and run clean migration replay, SQL/security/frontend suites and independent review.


## Service-role / KPI test reconciliation — 2026-12-30

Commit `aea6cfff557749b0493dfe0013a9603d273eb912` reconciles the shared `tests/database/18_service_role_rpc_claim_guards.sql` path.

The committed file combines both branch-specific test sets:
- Integration's River Ways platform operator roster and MFA controls, including service-role persistence diagnostics, AAL1 denial, AAL2 admission, inactive roster denial, ordinary-customer denial and helper privilege checks.
- Lessons 2's subject-only KPI authorization controls, including non-member denial, cross-business denial and the active same-business-member positive case.
- The KPI fixture's transaction-scoped advisory lock, fixed-ID/email collision preflight, insert-only fixture setup and enclosing transaction rollback.

Exact-head source readback confirms both assertion families and the fixture-safety controls. No PostgreSQL execution, collision-sentinel run, or migration replay has occurred. Exact-head Actions lookup returned no runs; Cloudflare build status is Skipped / Not deployed. The prior Vercel Ready preview belongs to an older commit and is not current-head evidence.

The separate test16 reconciliation is still open. Integration adds staff identity immutability and explicit service-role staff-deactivation/event coverage; Lessons 2 adds bounded approval-event retry/backoff/recovery/dead-letter coverage. The branch version also contains a fixture cleanup pattern that deletes a staff row by user/business before insert; do not import that cleanup. Reconcile only after making fixture setup collision-safe and preserving atomic rollback. Payment, manifest, workflow, privacy, booking and Android deltas remain under review.

Current PR compare: 220 ahead / 138 behind, 42 changed PR files, merge base `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`. PR #1203 remains draft/open/unmerged; production remains **NO-GO**.


## KPI guard fixture collision correction — 2026-12-30

Commit `77a3bffd0d31a3a4df6f472ec2f8a60b30920c98` removes the four `ON CONFLICT (id) DO NOTHING` clauses from the fixed-ID KPI fixture inserts in `tests/database/18_service_role_rpc_claim_guards.sql`. The transaction-scoped advisory lock and collision preflight remain. If a conflicting row appears after preflight, the insert now fails and the enclosing transaction rolls back; the test cannot silently continue with an unexpected row. This is a source-level safety correction, not a PostgreSQL test pass.

A source comparison of `tests/database/16_cross_module_journeys.sql` confirms the Lessons 2 branch includes both the integration-side staff identity-immutability assertions and Lessons 2's expanded approval-event retry/backoff/recovery/dead-letter coverage. Do not mark test16 reconciled until the full diff is reviewed for any target-only service-role/event assertions and cleanup/fixture safety. No SQL execution or CI run is claimed.


## Latest evidence refresh — 2026-12-30 14:21 UTC

- PR #1203 live readback: open, draft, unmerged, `mergeable=false`; 225 commits ahead, 144 behind the current integration branch, 42 changed PR files. The divergence is larger than the earlier 138-commit target delta; refresh the full compare and path inventory before any ancestry operation.
- Candidate code head `6e3a1a00c1c07eb8b96cfb6b417dbc145b00b57b`: exact-head GitHub Actions lookup returned zero pull-request workflow runs. Combined status includes Vercel Free/Hobby daily deployment quota failure (`api-deployments-free-per-day`, more than 100 deployments); do not upgrade the plan. Cloudflare reported both `avenize` and `fabric` as **Skipped / Not deployed** for this head. The previously observed Vercel Ready Preview belongs to an earlier commit and is not current-head validation.
- Source readback of `tests/database/18_service_role_rpc_claim_guards.sql`: platform MFA and KPI membership controls both present; collision preflight present; no `ON CONFLICT (id) DO NOTHING` fixture clauses remain.
- Source readback of `tests/database/16_cross_module_journeys.sql`: staff identity-immutability and retry/backoff/dead-letter assertions are both present. Full target-side semantic diff and PostgreSQL execution remain outstanding.
- No CI, SQL execution, clean migration replay, Preview/browser validation, independent review, certification, ancestry sync, merge, or production release is claimed. PR remains draft/open; production remains **NO-GO**.


### 2026-12-30 — platform-operator UUID overload regression closure

- Commit `5258d10cb788002a75e8244857773af0c2a886ae` strengthens `tests/database/18_service_role_rpc_claim_guards.sql` after comparison with the current master integration version.
- Added negative coverage that the `is_riverways_admin(uuid)` overload rejects an MFA-required operator at AAL1, positive coverage that the active AAL2 operator is recognized, and cross-subject denial when the caller supplies another user's UUID.
- Replaced the roster fixture's `ON CONFLICT DO UPDATE` with a plain insert so unexpected fixture collisions fail closed rather than mutating an existing roster row.
- GitHub source readback verified all three assertions and the plain insert at blob `97647f2d091f44f2b197f8988f0817ea9b54aad5`. This is source verification only; SQL execution, migration replay, CI, and independent review remain outstanding. PR #1203 remains draft/open/unmerged; production remains NO-GO.


### 2026-12-30 — restore non-owner staff identity regression coverage

- Compared current master integration branch against Lessons 2 for `tests/database/16_cross_module_journeys.sql`. The master branch had a non-owner staff regression case that was absent from Lessons 2: a regular member attempting to self-promote to owner or move their staff row to another business.
- Commit `8c5a6b415185c02b3ca7b835820b561cd0976506` restores both negative assertions in the existing cross-module journey suite.
- Fixture safety was strengthened: fixed-ID staff fixture uses `ON CONFLICT DO NOTHING`, then validates the exact business, user, role and active state. A mismatched pre-existing row fails closed; it is never overwritten.
- Source readback verified both attempted mutations, both SQLSTATE 42501 expectations, final tenant/role invariant, and fixture collision guard (blob `f5466c4c5a880e0aa0ee192d390295e606e18d69`).
- This restores the missing non-owner identity case while preserving Lessons 2 retry/backoff/recovery/dead-letter coverage and the inactive-member graph-write denial. It is source-verified only, not SQL-executed.
- Current master integration has advanced substantially: branch compare reports 230 commits ahead / 233 behind with merge base `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`; PR changed-file list currently reports 42 paths. Do not merge or synchronize until the full delta is reviewed and real two-parent ancestry is safely reconciled. Exact-head Actions still have no runs returned; production remains NO-GO.


### 2026-12-30 — restore staff-exit event assertion in identity journey

- Further comparison of `tests/database/16_cross_module_journeys.sql` found master integration also asserted that staff deactivation, performed under explicit trusted service-role context, emits and settles the `EmployeeExited` business event. Lessons 2 had the inactive-member access denial but omitted this event-side effect assertion.
- Commit `4a29d35ddbff8289dbfec14723846aed73a032a5` restores the event assertion, switches back to the subject-only JWT before probing inactive-member graph access, and uses explicit service-role context for reactivation before restoring the subject-only JWT.
- Readback verified the `EmployeeExited` processed assertion and the two trusted-context transitions (blob `a307bde151cecb1fa92a2a637c3076b8890b0aee`). Source verification only; SQL execution remains outstanding.
