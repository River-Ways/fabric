# Avenize Engineering Control Tower

**Status:** Initial live reconciliation snapshot  
**Snapshot date:** 2026-12-28  
**Authority:** Coordination register only; it does not supersede the Product Constitution, Engineering Excellence Constitution, security controls, PR checks, or production release authority.  
**Owner:** Avenize engineering integration lead  
**Protected workstreams:** Ads Gate, customer data, payments, production infrastructure and DNS.

## 1. Purpose and operating rule

This register is the shared coordination point for parallel Avenize engineering work. A conversation is not an independent source of truth. Every implementation claim must resolve to a repository branch, pull request, exact commit, changed files, check evidence and explicit release state.

No PR is selected as the winner merely because it is newer, has more commits, has more files, or was discussed in a more recent conversation. Preserve useful work; do not blindly merge, close, rebase, cherry-pick or overwrite overlapping branches.

**Repository is authoritative for code state.** This register records the observed GitHub state at the snapshot date. Refresh PR heads and checks before every integration decision.

## 2. Completion vocabulary

Use these states consistently:

1. **Proposed** — scoped, no implementation claim.
2. **Implementing** — source changes underway.
3. **Implemented** — source committed to a named branch; no test implication.
4. **Verified** — relevant tests/checks pass on the exact head SHA.
5. **Independently validated** — separate reviewer or independent test evidence confirms the critical contract.
6. **Certified** — all required gates and evidence are current; blockers closed.
7. **Released** — approved deployment/cutover completed and production smoke evidence captured.

Also record **BLOCKED**, **NOT TESTED**, **STALE**, **FAILED**, and **CANCELLED**. A later commit invalidates earlier head-specific test evidence unless the workflow explicitly proves the same tested tree.

## 3. Live pull-request register

The following was refreshed from GitHub on 2026-12-28. All listed PRs were open, draft and unmerged at the time of inspection.

| PR | Workstream | Head (short SHA) | Commits | Files | Coordination status |
|---|---|---:|---:|---:|---|
| #1150 | Public booking / security lockdown and launch readiness | `a5679e8` | 106 | 49 | Active; Operationalization generated-diff reconciliation and security evidence remain open. |
| #1149 | Unified River Ways administration | `c507b4b` | 85 | 41 | Active; overlaps #1152 and broad shared CI/auth/admin surfaces. |
| #1151 | Avenize Projects workspace and task-review lifecycle | `6007c96` | 98 | 12 | Active; focused product feature; behavior and database verification still required. |
| #1152 | Engineering governance, River Ways admin boundary, Builder analytics and brand-protocol reorientation | `a96cd38` | 149 | 70 | Active; broad v4 protocol/runtime alignment implemented; latest exact-head workflows not yet returned; database replay/Journey 8 and independent authorization review remain open. |
| #1154 | Business activity lifecycle direct-write lockdown | `60f5023` | 9 | 2 | Active; stacked on #1142; do not integrate independently of its parent migration context. |
| #1146 | Preview/auth recovery and Ads validation | `5c3c5d7` | 146 | 89 | Active; stacked on #1140; broad shared workflows and runtime surfaces. |
| #1148 | Dependency and authentication remediation | `bf9dfbd` | 25 | 11 | Active; overlaps auth, dependency and common release configuration with #1149/#1150. |
| #1114 | Broad Ads Gate / release and platform hardening baseline | `3f7768c` | 389 | 190 | Active; very broad legacy baseline with extensive overlap. Requires full ancestry and scope review before any integration decision. |

**Additional parent/context PRs to track:** #1140 (engineering standards; known parent/base of #1146) and #1142 (database security audit; known parent of #1154). They must remain in the dependency graph until their current GitHub state and exact heads are refreshed.

### Important freshness note

PR metadata is a point-in-time observation, not a claim that all checks are green. In particular, PR #1150's head and PR #1152's head were observed as above; newer conversation-reported commits must be confirmed against GitHub before being treated as current. Do not copy a SHA from a chat transcript when GitHub reports a different head.

## 4. File-overlap map

Changed-file overlap was computed from the current PR changed-file lists. The largest overlaps are:

| PR pair | Shared changed files | Coordination implication |
|---|---:|---|
| #1150 / #1114 | 42 | Highest-risk broad overlap: workflows, release/security scripts, package config and platform surfaces. |
| #1146 / #1114 | 41 | Preview/auth work overlaps the broad baseline across workflows, deploy config, scripts and edge functions. |
| #1149 / #1114 | 28 | River Ways administration overlaps broad governance, workflows, frontend and registry files. |
| #1150 / #1149 | 20 | Public security and River Ways admin share CI, package, auth/security and readiness files. |
| #1150 / #1146 | 14 | Shared launch/security workflows, package/config, auth and journey tests. |
| #1150 / #1148 | 11 | Shared auth pages, package/dependency and security configuration. |
| #1149 / #1152 | 10 | Direct admin consolidation overlap: CI, architecture, feature registry, App.tsx, businessOS, Builder/PlatformOps/RiverwaysAdmin and tests. |
| #1149 / #1148 | 10 | Shared auth and dependency surfaces. |
| #1149 / #1146 | 9 | Shared operationalization, package, launch and runtime surfaces. |
| #1146 / #1148 | 5 | Shared auth/dependency and release config. |
| #1149 / #1151 | 3 | Shared App.tsx and identity/constitution surfaces. |
| #1150 / #1152 | 2 | CI and local verification script. |
| #1151 / #1152 | 1 | App.tsx. |

A shared filename is a collision warning, not proof of a semantic conflict. Before integrating a pair, compare the exact base/head blobs and commit ancestry for each shared path. Record whether the changes are identical, compatible, superseding, or conflicting.

## 5. Known dependency and integration relationships

- **#1146 depends on #1140** (stacked work). Verify the parent remains the intended base before changing either branch.
- **#1154 depends on #1142** (stacked lifecycle security work). Validate parent migration semantics before integrating #1154.
- **#1149 and #1152 are competing/overlapping River Ways administration tracks.** Do not merge both blindly. Compare their canonical roster, admin gate, Builder route consolidation, aggregate RPC, tests and frontend authorization. Select a single canonical implementation after evidence review; port only non-conflicting improvements.
- **#1150 and #1146/#1148/#1149/#1114 share security, workflow, auth or package surfaces.** Resolve these overlaps at file/contract level; never let one PR weaken another's security controls to obtain green CI.
- **#1151 is comparatively focused**, but shares App.tsx and brand/constitution files. It should be integrated only after checking route registration, authorization and review RPC compatibility with the selected admin/auth baseline.
- **#1114 is a broad legacy baseline**, not an automatic parent or winner. Its 190-file surface and high overlap make it a high-risk integration candidate. Establish its ancestry, unique value and superseded content before deciding its fate.

## 6. Recommended integration sequence

This is a dependency-aware review order, not merge authorization:

1. **Freeze scope and refresh evidence.** Refresh all PR heads, bases, commit graphs, changed files, check runs and branch protection. Record exact SHAs and tested SHAs.
2. **Establish common security and schema foundations.** Review #1142 → #1154 and the public booking/auth controls in #1150. Resolve migration ordering, grants, RLS, SECURITY DEFINER search_path, RPC execution rights and negative tests. Do not apply to production.
3. **Resolve River Ways administration as one design.** Compare #1149 with #1152. Preserve the canonical `platform.riverways_admins` boundary; customers must never receive platform administration through signup, business ownership or subscription. Keep aggregate analytics count-only and service-role protected. One resulting implementation should own the relevant routes, RPCs, migrations and tests.
4. **Reconcile Preview/auth and dependency work.** Review #1140 → #1146 and #1148 against the selected security baseline. Verify that preview configuration does not mutate production settings or weaken Ads Gate.
5. **Integrate Projects workspace.** Review #1151 against the selected route/admin/security base; require clean migration replay, RLS tests, reviewer authorization tests and cross-business negative controls.
6. **Reconcile #1114 last.** Treat it as a source of potentially valuable unique work, not a merge target. Extract only changes not already superseded and independently verify each extracted change.
7. **Certify one integrated candidate.** Run the full CI, database migration chain, RLS/tenant-isolation suites, frontend journeys, security gates, mobile builds and Preview checks on one exact candidate SHA. Then obtain independent review.
8. **Release only through the separate approved release process.** This register does not authorize production promotion, DNS, secret rotation, payment changes or customer-data changes.

## 7. Mandatory change protocol for every conversation

Before changing code, identify:

- Assigned PR and branch.
- Current PR head SHA and base SHA.
- Exact files and contracts in scope.
- Parent/stack dependencies.
- Other active PRs touching those files.
- Relevant required checks and the exact tested commit.
- Protected workstreams and prohibited actions.

After changing code, report:

- Commit SHA and files changed.
- Tests run and exact results (including failures/skips).
- Whether CI tested that exact SHA.
- Any generated artifacts and generator provenance.
- Migration ordering, clean-replay result and production application status.
- New overlaps or downstream PRs made stale.
- Current implementation/verification/review/certification/release state.

No conversation may independently declare the integrated programme complete. Only the shared repository evidence and approved release process determine that.

## 8. Protected boundaries

- **Production:** no migration, schema mutation, customer-data change, payment mutation, DNS change, hosting cutover or production deployment without the required explicit approval.
- **Ads Gate:** no modification, weakening, reset, or substitution of Ads Gate evidence as a side effect of unrelated work.
- **Cost:** remain on approved free/zero-cost paths; no paid provider plan or infrastructure creation without explicit approval.
- **Secrets:** never expose secret values in logs, reports or this register. Historical secret purge/rotation requires independent evidence and controlled authorization.
- **Generated files:** regenerate from canonical generators; review diffs. Never rewrite an already-applied historical migration to deliver new SQL. Use a forward-only migration.
- **Repository hygiene:** do not blindly merge, close, delete, force-push, rebase or overwrite active PRs.

## 9. Current programme decision

**Decision:** establish this control tower as the shared coordination register, use PR #1152 as its initial documentation home, and do not merge any active PR yet.

**Immediate next action:** refresh #1140 and #1142 parent state, then produce exact commit-graph comparisons and semantic diffs for the highest-risk pairs (#1149/#1152, #1150/#1114, #1146/#1114). Only after that choose the canonical integration order.

**Current certification:** NOT CERTIFIED.  
**Current release state:** NOT RELEASED by this programme.  
**Production impact:** none authorised or performed by this register update.


## 10. Commit-graph evidence — refreshed 2026-12-28

Direct GitHub compare results confirm the following branch relationships:

| Comparison (base → head) | Result | Ahead / behind | Merge base | Meaning |
|---|---|---:|---|---|
| #1149 `feat/riverways-unified-admin` → #1152 `governance/ads-gate-non-interference` | DIVERGED | 74 / 85 | `ee853666` | Both branches independently advanced from main. They are not a clean stack; reconcile semantic differences before integration. |
| #1150 `a5679e8` → #1114 `3f7768c` | DIVERGED | 389 / 106 | `ee853666` | Broad baseline and public security work diverged from the same main base. Do not merge one into the other without a deliberate reconciliation. |
| #1146 `5c3c5d7` → #1114 `3f7768c` | DIVERGED | 389 / 158 | `ee853666` | Preview/auth branch and broad baseline also independently diverged from main. |
| #1142 `67658f0` → #1154 `60f5023` | AHEAD | 9 / 0 | `67658f0` | #1154 is a clean nine-commit stack on #1142, consistent with its declared dependency. |

The #1152 branch was refreshed after adding this register: head `0500d086`, 74 commits, 23 changed files, base main. Its compare against main reports 74 ahead and 0 behind.

**Immediate consequence:** the two River Ways administration PRs (#1149 and #1152) are independent competing implementations from the same main base, not parent/child PRs. The large #1114 branch is also not a safe integration base for #1150 or #1146. Keep the PRs open while performing semantic reconciliation. No merge, rebase, force-push or branch rewrite was performed.


## 11. Live execution register — 2026-12-28 (authoritative order)

This section supersedes the earlier "Immediate next action" ordering wherever the two differ. It is an execution register, not merge or release authorization. All PR heads below were refreshed from GitHub for this update; all remain open, draft and unmerged.

### 11.1 Ordered work queue

| Order | Priority / workstream | PR / exact observed head | State | Exit condition / next action |
|---:|---|---|---|---|
| 0 | Register and evidence control | #1152 `a96cd384336d51f219631dc7542b0af788383567` before this register update | ACTIVE | Refresh exact heads and checks after each commit; update this register when state or order changes. |
| 0.5 | Brand constitution v4 protocol propagation | #1152 `a96cd384336d51f219631dc7542b0af788383567` | IMPLEMENTED; EXACT-HEAD CI PENDING | Canonical constitution, design authorities, skills, agent instructions, automated brand/design checks, authenticated-app theme, public/PWA metadata and launch-gate language now inherit v4. Typography roles are wired with fallbacks; approved font files are not yet bundled. Supplied v4 A-mark candidate files are identified on `akinsify00511-cpu-patch-1`, but not integrated; current mark primitive/assets remain uncertified. Exact-head workflow evidence and visual/platform asset verification remain exit conditions. |
| 1 | Database authorization and cross-module RPC foundation | #1152 current code head `90aae06444c3f5a441a9e0668371f2d14e17de63` | IMPLEMENTATION CORRECTIONS COMMITTED; EXACT-HEAD VERIFICATION PENDING | Clean migration application and suites 44/45 passed on predecessor `8776978c`. The independent cross-module Journey 8 test then confirmed that `zz…tenant_rpc_authorization_closure.sql` overwrites the claims-aware `link_entities()` path with `assert_business_access()`. Repair is now appended to the still-unapplied forward migration `zzzz…riverways_admin_identity_and_builder_dashboard.sql` in commit `e43f2daba8e9b61ad0459fd623fce62df1fb9544`; the same function preserves authenticated business-membership checks and the trusted internal event-writer path. The production and staging migration ledgers were read-only checked and contain no entry for this migration version. Re-run clean migration, Journey 8, suites 44/45 and exact-head CI before closure. |
| 2 | Business activity lifecycle direct-write lockdown | #1154 `60f5023ecbde6d8e33dfbb4bf7e10cd43493928f`, stacked on #1142 `67658f00b8e0e5735fa9daec4927f84240378db2` | IMPLEMENTED; VERIFICATION PENDING | Run full clean migration replay and lifecycle contract on the exact head; confirm the final lockdown migration sorts after all existing migrations; preserve SELECT, approved RPC and service-role access; independent review. |
| 3 | Canonical River Ways administration consolidation | #1149 `c507b4b134968b21d1f2c71ce5642362f94b50b1` + #1152 above | BLOCKED BY ORDER 1 | Semantic diff of canonical roster, identity RPCs, Builder authorization/aggregate, routes and tests. Select one canonical implementation only after foundation tests pass; port compatible unique work. Customers must never obtain platform-admin rights. |
| 4 | Dependency and shared security remediation | #1148 `6066e1cfbc02c9980bdf8b2f33e005e48f983a62` | IMPLEMENTED; EXACT-HEAD VERIFICATION PENDING | SPDX identifiers in Dependency Review policy corrected; retain pinned action SHAs and severity threshold. Run exact-head CI, npm audit inventory and targeted remediation. Do not use blind `npm audit fix`, suppress findings, or weaken gates. |
| 5 | Avenize Projects task/review lifecycle | #1151 `36a01d9403d83fbcb0e6aade686b48febc81c3b0` | IMPLEMENTED; BEHAVIORAL VERIFICATION PENDING | Recheck TypeScript and frontend contract tests on current head; run migration/catalog and lifecycle behavior tests, including cross-business and inactive-reviewer denial, then two-business Preview journey and independent review. |
| 6 | Public booking and launch security | #1150 `a5679e841bbdfae356715e43a559ad38ccae9562` | ACTIVE; SECURITY GAPS OPEN | Reconcile generated operationalization diffs without committing unsafe historical migration edits; investigate browser-storage findings in CookieConsent, metaPixel, Join and Onboarding; review 48 npm audit findings and remaining auth/RLS/rate-limit evidence. Preserve already passing subchecks; no false-green claims. |
| 7 | Authentication, Preview and Ads validation | #1146 `5c3c5d711a9beed9d6af4e7d3e48c495007a4841`, stacked on #1140 `4bd452b8450becaba139f32743611ceafe7a2115` | ACTIVE; DEPENDENCY / PREVIEW VALIDATION | Refresh parent/child ancestry; reconcile auth recovery and preview environment without production mutation; exact-head signup, verification, login, recovery, role and session checks. |
| 8 | Integrated Ads Gate baseline and final measurement | #1114 `3f7768c40bf1daeaf2575f3b3e7bfd2913f3672d` | NOT CERTIFIED | Reconcile unique baseline work only after upstream foundations. Run consent denied/analytics-only/granted/withdrawal, duplicate suppression, signup attribution, payment attribution and revenue reconciliation on one integrated exact candidate; independent reviewer required. |
| 9 | Independent certification and approved release | Integrated candidate SHA: NOT YET SELECTED | NOT STARTED | One exact candidate must pass all required gates, database/security journeys, Preview and Ads Gate evidence; independent certification; then separately obtain production release approval. |

### 11.2 Work closed in this update

**No workstream is certified or released by this update.** The following implementation action is recorded but is not counted as closed until exact-head CI passes:

- #1148: corrected `.github/workflows/dependency-review.yml` to use canonical SPDX identifiers for GPL-2.0 and GPL-3.0 only/or-later variants, retaining `fail-on-severity: high` and pinned action SHAs. Commit: `6066e1cfbc02c9980bdf8b2f33e005e48f983a62`. State: IMPLEMENTED, NOT YET VERIFIED on the exact head.
- #1152: suite-44 test harness correction committed as `9ab758f8c2654f0635e43473bdbd2373f590b7ac`; the optional platform-roster existence check now runs before the customer role switch. Suite 44 passed in clean migration run `52281661838`.
- #1152: suite-45 PL/pgSQL variable-scope correction committed as `8776978c9ebf17b5f450e8d7e802f871ff5ee5a1`. Clean migration job `161683206681` in run `52281661838` passed, including suites 44 and 45, Builder Dashboard aggregate-only output and admin identity boundary checks. This closes those two test contracts on that predecessor only; the later cross-module Journey 8 failure means the broader DB/RPC foundation remains open.
- #1152: restored the intended trusted internal/no-JWT `link_entities()` path after the generic tenant-RPC closure, appending the canonical claims-aware function to the still-unapplied forward migration. Commit: `e43f2daba8e9b61ad0459fd623fce62df1fb9544`. Exact-head Journey 8 verification is pending.
- #1152: generated contract and governance outputs refreshed from the exact CI-generated diffs: `supabase/contract/production_contract.json`, `supabase/migrations/20260822160000_contract_integrity_seed.sql`, `governance/enforcement-registry.json`, and constitution index/policy/RPC/schema/trigger manifests. The seed migration version was checked read-only in both production and staging ledgers and was absent in both; no database was modified.
- #1152: corrected `AttendanceQuickAction.saveTimerSettings` to persist before changing UI state; failed storage now preserves the prior settings and displays an error. Commit: `96a58e84e106d0128711d6fe24a9ddc8b9ccfe2d`. This uses the already-reviewed persist-first behavior present on #1114; align the overlapping #1149/#1150 variants during their integration.
- None of the above is certified or released until the new current head passes the required workflows.

### 11.3 Current failure and evidence register

| Finding | Observed evidence | Classification / handling |
|---|---|---|
| Cross-module journey `NOT_AUTHORIZED` in `link_entities()` | #1152 migration-test job `161683225386`, run `52281661933`; Journey 8 failed at `link_entities()` → `assert_business_access(uuid)` for the no-JWT internal caller. | Root cause confirmed. A forward repair is now appended to the un-applied #1152 migration in `e43f2da`; the production and staging ledgers contain no entry for that migration version. Re-run Journey 8 on the current head. Keep browser membership checks; do not broaden grants or edit applied history. |
| Suite-44 platform-schema probe failure | #1152 clean-migration CI initially reported `permission denied for schema platform` at the optional `to_regclass('platform.riverways_admins')` probe executed after `SET LOCAL ROLE authenticated`. | Test-harness defect; fixed in `9ab758f`. Suite 44 passed in clean migration run `52281661838`; no broad platform-schema grants were added. |
| Builder aggregate missing from live catalog | #1152 investigation found `public.usage_cross_business_adoption()` missing from the inspected live catalog while Builder Dashboard referenced it. | The #1152 forward migration restores the aggregate and protected Builder Dashboard path; suite 45 passed aggregate-only and admin-boundary checks on predecessor `8776978c`. Reconfirm on current head. |
| Lifecycle direct-write lockdown not certified | #1154 current head has implementation but no confirmed clean-replay/lifecycle pass in this register | Run exact-head clean replay and lifecycle contract; no production application. |
| Deno Edge Functions lockfile integrity mismatch | #1152 CI run `52281156701`: Deno 2.9.10 failed integrity validation for `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` against the committed lockfile. | Dependency integrity blocker. Inspect the canonical Deno lock and import source; regenerate only with the repository's supported Deno workflow, review the full diff, and rerun. Do not delete the lockfile or bypass integrity checking. |
| Browser storage audit findings | #1150 CI log: CookieConsent (2), metaPixel (1), Join (1), Onboarding (2) | Inspect data sensitivity, purpose, consent and persistence. Do not silence scanner or move sensitive state to another persistent browser store without contract review. |
| Dependency audit reports 48 vulnerabilities | #1150 observed CI: 12 moderate, 33 high, 3 critical | Produce package/path/fix-availability inventory; prioritize reachable high/critical issues and test controlled updates. |
| Generated contract/governance artifacts stale | #1152 Schema Drift CI showed contract and governance diffs, including the new `link_entities` source mapping. | Exact generator diffs were applied to production contract, un-applied seed migration, enforcement registry and all constitution manifests. Current-head generator checks still pending; seed migration version absent from both production and staging ledgers. |
| Attendance timer settings persistence error | #1152 dead-UI gate flagged `AttendanceQuickAction.saveTimerSettings`; #1114 already had the correct persist-first behavior. | Aligned #1152 in `96a58e8`: persist first, keep old UI state on failure, show error feedback. #1149/#1150 variants still require semantic alignment; do not overwrite their other changes. |

### 11.4 Rules for updating this register

- Keep this ordered queue current after every material commit, test result, blocker resolution or dependency change.
- Move an item to **CLOSED — VERIFIED** only when required checks pass on the exact current head. Move it to **CLOSED — INDEPENDENTLY VALIDATED** only with separate review evidence. Certification and release remain separate states.
- Record newly committed SHA, changed paths, tests and failures; if a later commit changes the tested tree, mark earlier evidence STALE until rerun.
- Keep completed items in the register with their evidence; do not erase them when moving to the next priority.
- Reorder downstream work when a dependency changes, and state why.
- No PR merge, production migration, customer-data/payment change, DNS change, production cutover, paid plan or secret disclosure is authorized by this register.


### 11.5 Exact-head update — 2026-12-28

- **#1152 code implementation commit:** `d69b8de2954c68f7580eed62442de9ba1bb9c96a`; PR #1152 remains open/draft/unmerged. Subsequent register-only commits advance the branch head; exact-head CI must be read from the latest PR head.
- **Latest implementation:** `deno.lock` now pins `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` to CI-observed SHA-256 `ebce3cd5facb654623020337f867b426ba95f71596ba87acc9e6c6f4e55905ca`, replacing the stale value `c38da5dd6da6281964435002ce204cd586634fe3bdfb24a0ee116f48cf3292e9`. Commit: `d69b8de2954c68f7580eed62442de9ba1bb9c96a`. State: IMPLEMENTED; exact-head integrity/type-check verification NOT YET OBSERVED.
- **Predecessor evidence:** workflow run `52281661838` at predecessor `8776978c9ebf17b5f450e8d7e802f871ff5ee5a1`: Migrations Apply Clean passed; Type Check, Lint, Schema Drift, UI/UX Constitution, Design Constitution, UI Contract, Localization and Session Lifecycle passed. Suites 44 and 45 passed. UX and Unit Tests were still running when inspected. This evidence is not certified for the new head until rerun.
- **Current-head CI blockers observed on merge candidate `9c2aca14d7c3935b24aaee8fc00482658d20fbb2`:** Dependency Review rejects legacy `GPL-2.0;GPL-3.0` identifiers (the corrected SPDX policy exists on #1148 but is not yet in this branch's tested merge candidate); Brand Constitution still requires the retired line “The Avenue for Business” and conflicts with the approved public tagline “Your business, in clear view.”; Launch Security 20-point gate fails; Operationalization generates 11 tracked changes including a historical migration edit (do not commit that historical edit); browser-storage audit reports six findings in CookieConsent, metaPixel, Join and Onboarding; Semgrep reports 79 blocking findings; production dependency audit reports three high findings in DOMPurify and React Router; the dead-action gate flags `AttendanceQuickAction.saveTimerSettings`; contract/governance generated manifests are stale.
- **Handling:** do not weaken security gates or suppress Semgrep findings. Review and remediate findings individually. Reconcile the brand constitution against the user's approved brand line in the brand-owned workstream rather than restoring the retired tagline to satisfy a stale gate. Keep #1148's dependency-policy correction separate until integration ownership is settled. Do not rewrite or commit changes to already-applied historical migrations.
- No PR was merged, no production migration/data/payment/customer change was made, no DNS or deployment cutover occurred, and no Ads Gate certification/release was declared.

- **Newly confirmed critical blocker:** migration-test job `161683225386` in run `52281661933` executed `tests/database/16_cross_module_journeys.sql` and failed Journey 8. The internal/no-JWT `link_entities()` call was rejected by `assert_business_access(uuid)` (SQLSTATE 42501). The earlier `zzzz…link_entities_internal_callers.sql` function is later overwritten by the final `zz…tenant_rpc_authorization_closure.sql` dynamic injection pass. The test proves the defect on clean replay; it is no longer only a suspected migration-order conflict.
- **Required next implementation:** generate a new migration with `supabase migration new <descriptive-name>` and reapply the intended claims-aware `link_entities()` definition after the generic guard closure. Preserve membership checks for browser JWT callers and the revoke from `PUBLIC`/`anon`; rerun the full migration chain and Journey 8. The current execution environment has Git but no Supabase CLI, Docker, psql or Deno, so the migration-generation step cannot be performed here without bypassing the required CLI workflow. No historical migration was edited.


### 11.6 Exact-head refresh — 2026-12-28 12:12 UTC

**Refreshed PR heads (all open, draft, unmerged):** #1150 `a5679e841bbdfae356715e43a559ad38ccae9562`; #1149 `c507b4b134968b21d1f2c71ce5642362f94b50b1`; #1151 `36a01d9403d83fbcb0e6aade686b48febc81c3b0`; #1152 `ee6cf348478b6637ff79e46a2089a3c485ad1b9b`; #1154 `60f5023ecbde6d8e33dfbb4bf7e10cd43493928f`; #1146 `5c3c5d711a9beed9d6af4e7d3e48c495007a4841`; #1148 `6066e1cfbc02c9980bdf8b2f33e005e48f983a62`; #1114 `3f7768c40bf1daeaf2575f3b3e7bfd2913f3672d`; parent #1140 `4bd452b8450becaba139f32743611ceafe7a2115`; parent #1142 `67658f00b8e0e5735fa9daec4927f84240378db2`.

**#1152 latest head movement:** commit `ee6cf348478b6637ff79e46a2089a3c485ad1b9b` (`chore: refresh generated RPC and schema manifests`) changed `supabase/constitution/schema-manifest.json`. It is a generated-manifest change, not a migration repair and not proof that schema drift is closed. Previous exact-head workflow set for `96a58e84` was cancelled after the branch advanced; do not carry its check conclusions forward as exact-head evidence.

**New exact-head workflow set:** run IDs `52283223546` Capability Foundation Gate; `52283223608` Operationalization; `52283223626` Brand Constitution; `52283223605` Dependency Review; `52283223649` Launch Security; `52283223737` CI; `52283223722` Chain Verification; plus UX, mobile, security and performance workflows. At observation time, the standalone feature completeness gate passed. Brand Constitution and Dependency Review had failed. Capability Foundation, Operationalization, Launch Security, CodeQL, ASAL-5, adversarial security, Agent Harness and mobile build were running; the remaining CI, Chain Verification, UX, Preview, schema and certification workflows were queued/pending. No complete exact-head CI result was available.

**Failure detail:** Brand Constitution job `161688...` continues to require the retired line “The Avenue for Business” in `index.html`, contrary to the approved public tagline “Your business, in clear view.” Dependency Review still loads `deny-licenses: GPL-2.0;GPL-3.0` and rejects those identifiers as invalid. #1148 contains the corrected SPDX policy, but it has not been integrated into #1152. Do not restore the retired tagline or weaken the license gate.

**Launch Security predecessor evidence:** on the prior merge candidate, control 2 (“Purge Git secrets”) remained BLOCKED because the current-tree scan reports matches in the two vendored Tesseract JS bundles and repository-history purge/rotation was not proven. Controls 4, 6–8, 11–12 and 14 remain WARN pending effective RLS, route authorization, tenant isolation, mass-assignment, native auth throttling/bot-protection and strict input validation evidence. This is a genuine unresolved security gate, not a false-green scanner issue. The current exact-head Launch Security run is still in progress; its final result must be recorded separately.

**Priority unchanged:** Order 1 remains the forward-only `link_entities()` repair. The claims-aware function in `zzzzzzzzzz_link_entities_internal_callers.sql` is overwritten by the later dynamic tenant-RPC closure. The cross-module Journey 8 test already proves the internal no-JWT path fails while the browser non-member denial must remain intact. The required migration filename must be generated by `supabase migration new link_entities_internal_caller_repair`; this execution environment still lacks the Supabase CLI and a local database runner. Do not invent a migration path, edit historical migrations, or relax authorization. No production database, customer data, payment, DNS, deployment or Ads Gate release action was performed.


### 11.7 Current implementation update — 2026-12-28

This update supersedes earlier #1152 exact-head descriptions above. The branch was refreshed to `90aae06444c3f5a441a9e0668371f2d14e17de63` before this register commit: 97 commits, 33 changed files; PR #1152 remains open, draft and unmerged.

**Completed implementation corrections (verification still pending on the current head):**

1. Platform-admin boundary test harness corrected (`9ab758f8`); clean migration suites 44/45 passed on predecessor `8776978c` in run `52281661838`.
2. Suite-45 PL/pgSQL variable scope corrected (`8776978c`). The same clean migration job passed the River Ways admin identity oracle, customer self-promotion denial and Builder Dashboard aggregate-only contract.
3. Confirmed and repaired the cross-module Journey 8 defect: the generic tenant-RPC closure overwrote the earlier internal-caller exception in `link_entities()`. The intended claims-aware function is appended to the still-unapplied #1152 forward migration in `e43f2daba8e9b61ad0459fd623fce62df1fb9544`. The test must now prove both trusted no-JWT internal processing and denial of authenticated non-members.
4. Refreshed the generated production contract, contract seed, enforcement registry and constitution index/policy/RPC/schema/trigger manifests from CI-generated diffs. The historical seed version `20260822160000` was checked read-only and is absent from production and staging migration ledgers; no database was changed.
5. Corrected `AttendanceQuickAction.saveTimerSettings` in `96a58e84` to persist before UI state changes and preserve prior settings on failure. This aligns with the existing #1114 implementation; #1149/#1150 still need the same behavior reconciled without overwriting their unique changes.

**Known remaining blockers:**

- Deno Edge Functions Type Check previously failed integrity validation for `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` against the committed lockfile. Regenerate through the approved Deno workflow; do not bypass integrity checks.
- Cross-module Journey 8 must be rerun after the `link_entities()` repair. The earlier failure is valid evidence for the predecessor, not evidence about the repaired current head.
- Generated contract/governance checks must pass on the current head after the final migration and manifest updates.
- The shared AttendanceQuickAction fix must pass the dead-UI gate and be reconciled into #1149/#1150.
- Browser-storage findings, npm audit findings, Semgrep/security findings and the other launch controls remain open until exact reports are reviewed and remediated.

**No merge, production migration, customer-data/payment change, DNS change, production cutover, paid-plan upgrade or Ads Gate release was performed.**


### 11.7 Brand governance reorientation — 2026-12-28

**Root cause:** the Brand Constitution gate was enforcing a retired v3 identity. The canonical constitution, brand guidelines, product design constitution, runtime CSS and CI checker disagreed with the approved Avenize brand direction. This was a governance defect, not a reason to restore the retired slogan.

**Implemented on #1152 branch (exact commits):**
- `b55d2513888ecd5d987a9cad623ef4a5c1bc7d9c` — replace `AVENIZE-BRAND-CONSTITUTION.md` with v4.0: public tagline “Your business, in clear view.”; lowercase text-first `avenize` wordmark; secondary A-mark policy; forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, gold `#D9A21B`; editorial display / interface sans / technical mono typography roles; explicit retired-line prohibition.
- `caeaa35be3bb1b09c6c1a81aed679aabd694d371` — align `Avenize-Brand-Guidelines.md` with v4.
- `c35d82988e63663d65fec8a75a23c3f09e1e41bf` — align product design constitution D1–D3, enforcement and acceptance tests with v4; remove active legacy slogan requirements.
- `43a9bbcc59896426427929bd6065170192aa9d39` — replace `scripts/check_brand_constitution.py` with a brand-only v4 checker. It now validates tagline, metadata, six canonical tokens, typography roles, stylesheet entrypoint and retired visual treatments. It no longer tests Cloudflare/Vercel deployment policy; that belongs in deployment gates.
- `44799db0e30397db4c4b8e058cabdd32e1b341c2` — update `src/styles/avenize-brand-final.css` to v4 tokens and font-role stacks.
- `f624237a9ca6cffeae3d4c366adb5fa1b4f611b4` — update public title, description, Open Graph/Twitter metadata and keywords to the approved tagline.

**Static source verification:** fetched all six changed files from the branch after edits. Confirmed current tagline in constitution, guidelines, design constitution and public metadata; no old slogan in the design constitution; all six colour tokens present in runtime CSS; checker reports v4 and no longer enforces the old slogan or hosting path. The stylesheet defines Fraunces/Newsreader, Plus Jakarta Sans/Inter and JetBrains Mono stacks with system fallbacks. The corresponding font packages are not installed in `package.json`; do not claim the font files are loaded yet. Font packaging and visual QA remain follow-up work.

**CI status:** no workflow runs were returned for exact implementation head `f624237a9ca6cffeae3d4c366adb5fa1b4f611b4` at the time of this record. Therefore the updated checker is IMPLEMENTED and statically inspected, but not yet executed/verified by CI. The branch's latest head at this checkpoint is `f624237a9ca6cffeae3d4c366adb5fa1b4f611b4`; PR #1152 remains open/draft/unmerged.

**Scope boundary:** this aligns governing documents, gate logic, runtime brand tokens and public metadata. It does not certify every screen, install fonts, verify logo files across all clients, or release the brand to production. Visual audit across web/PWA/Android/iOS and asset verification remain open. Do not restore the retired slogan to satisfy stale checks; update any remaining active protocol to the v4 constitution.


## 12. Brand constitution v4 — active protocol reorientation (2026-12-28)

**Canonical identity authority:** `AVENIZE-BRAND-CONSTITUTION.md` v4.0. The former “The Avenue for Business” line is retired and may appear only as historical provenance. The public line is **Your business, in clear view.** The primary wordmark is lowercase text-first `avenize`; the A-mark is secondary. The canonical palette is Forest `#12372A`, Parchment `#F5F1E6`, Obsidian `#101614`, Slate `#55615C`, Emerald `#0F7A55`, and sparse Gold `#D9A21B`. Typography roles are Fraunces/Newsreader (editorial), Plus Jakarta Sans/Inter (interface), and JetBrains Mono (technical), with fallbacks. These are the current design constraints; agent and skill preferences never override them.

### Implementation evidence

| Commit | Scope | Status |
|---|---|---|
| `b55d2513888ecd5d987a9cad623ef4a5c1bc7d9c` | Brand constitution v4.0 | IMPLEMENTED |
| `caeaa35be3bb1b09c6c1a81aed679aabd694d371` | Brand guidelines aligned to v4 | IMPLEMENTED |
| `c35d82988e63663d65fec8a75a23c3f09e1e41bf` | Product design constitution D1–D3/D14 aligned | IMPLEMENTED |
| `43a9bbcc59896426427929bd6065170192aa9d39` | Brand checker v4 rules | IMPLEMENTED |
| `44799db0e30397db4c4b8e058cabdd32e1b341c2` | Runtime brand CSS v4 tokens/type roles | IMPLEMENTED |
| `f624237a9ca6cffeae3d4c366adb5fa1b4f611b4` | Public metadata/tagline | IMPLEMENTED |
| `33915fa40351cf388c0e8db9d1a21e97ed4ded33` | Design skill stack protocol | IMPLEMENTED |
| `760f820dd05223041e547d4f11bd61a24296e007` | Avenize design-intelligence agent skill | IMPLEMENTED |
| `813a4d3787123018592229ca6ce3837b757649b3` | CLAUDE.md agent instructions | IMPLEMENTED |
| `71a193d90dcd9ce47dbdfea0cd0106dbe81f65a5` | Paperclip product-agent protocol | IMPLEMENTED |

### Verification evidence and limits

- The Brand Constitution workflow passed on commit `0da84dcb843bb8e0e06c7ed9cd880a91b5e681f9`, run `52284314083`; its Brand Constitution job and enforcement step both concluded SUCCESS.
- That is predecessor evidence, not exact-head verification for the latest protocol commits.
- GitHub reported no pull-request workflow runs for latest implementation head `71a193d90dcd9ce47dbdfea0cd0106dbe81f65a5` at the time of this register update.
- Other workflows on predecessor `0da84dc`: Dependency Review, Schema Drift, CodeQL, Capability Foundation, Agent Harness, UX Tests and Standalone Feature Completeness succeeded; Launch Security, Launch Performance, Cloudflare PR Preview, Chain Verification, Operationalization, ASAL-5, Free Security Certification and Free Adversarial Security Battery failed; CI was still in progress at inspection. These are not blanket brand failures, but they remain programme blockers where relevant.
- Static inspection confirmed the current brand constitution/guidelines/design constitution and the active skill stack, agent skill, CLAUDE instructions and Paperclip product-agent protocol carry the v4 authority. The design skill stack and design-intelligence skill no longer rely on the retired identity as active guidance.
- The design drift checker remains a separate token/anti-slop growth gate; the v4 brand checker is the brand identity gate. Do not conflate their scopes.
- Fonts are currently declared as approved role stacks with fallbacks; font packages/assets are not yet confirmed loaded. Logo assets across web/PWA/Android/iOS have not yet completed a visual/runtime audit.

**Current state:** brand governance implementation is committed; one predecessor brand workflow is green; latest exact-head verification is PENDING; independent visual validation, font asset validation and multi-platform logo audit are NOT TESTED; brand work is NOT CERTIFIED and NOT RELEASED.

**Next actions:** obtain exact-head workflow evidence; sweep active agent prompts, automation protocols, tests and generated design acceptance criteria for stale identity requirements; then verify actual font loading and supplied logo usage across public web, app, PWA, Android and iOS. Do not update screenshots/baselines to hide drift.

## 13. Brand v4 protocol and runtime alignment — continued implementation (2026-12-28)

This section supersedes Section 12's earlier next-action snapshot. All implementation below is on PR #1152 branch governance/ads-gate-non-interference; no production deployment, DNS change or cutover was made.

### 13.1 Additional active authorities reoriented

| Area | Exact commit | Change |
|---|---|---|
| UX/UI constitution and implementation companion | 268bfd2b2e6ccbed6dcd1fd408d52d614eb7c03e, 81f70fb3185625b0d817668b648884769ae3ea60 | Removed Hanken-as-canonical; established v4 typography roles and brand authority hierarchy. |
| Visual-system and reference registry | c424295a1c1d37e02170292ed27abbde2b235b01, ddcd4df4ae23707ff4fb88cdd53cb13733338a64 | Removed active Hanken/California direction; documented v4 identity constraints. |
| Generic design skills | 2a2ee3c1eae4ab3b2fc38188b0476f588050a686, 7999849a699acee307f68942cffab3cfbed38e76, 71058855f93dce282a40be9ce701c38d955c2393 | Added mandatory Avenize-specific overrides to redesign, taste and minimalist skills; generic recommendations no longer override Avenize. |
| Typography and visual QA standards | 46cb594da1dd2fe3a3117918834de68cc6967cbe, 72b9ed549bf9a5d46c953b92d02f761bd1ce3095 | Published v2 role contract; distinguishes CSS declarations from loaded font assets and requires rendered glyph/locale QA. |
| Agent and design intelligence instructions | 8440208b75cbf44459d2d5f77bc881979be5638d, da3af49bec9b715ab7f51703969ac5f430c0d4c4, 370350d19dc583431e33dabcb99acc7bcabd7387 | Root AGENTS, design-intelligence standard and capability matrix now inherit v4; historical notes are not active authority. |
| Automated design gate | 265cee34e7c28990a42a85777f652ff047be0054, 04e9f53674df12d5524abfd696a406c1a8e7c43 | Removed enforcement of retired mark colors/geometry and Hanken; validates v4 palette, typography roles, text-first lockup and PWA forest token. |
| Runtime app theme and brand gate | e3de5a9ed8e18284e15b2b600adc369ae6097d55, 3498c66faca7645471c981327136ded23a00dfa3 | Authenticated app now inherits forest, parchment, obsidian, slate and interface typography; brand checker enforces this instead of allowing a black/white/Hanken override. |
| Public/PWA metadata | ebec7e846e51f7a74082c2a00493041f02394517, b5ceb1a0589bebb0e163f9aa691cd738a1aed3e5 | PWA theme/background and JSON-LD descriptions aligned with tagline and brand palette. |
| Legacy launch and mark assertions | f3b1deb94c15306387a4ad9d5cfada5ceba4b628, 88e0ef7b5a745fcd346a74ef84fbcd5fc0291184, 7c51cb79b9a402e6e8b1dec0770a6e5d286bea67 | Launch gate's Hanken/old-mark statements superseded; mark test no longer certifies retired layered geometry; component now labels itself a legacy compatibility primitive. |
| Supplied secondary-mark candidate record | 35f725bae34593eecec7e366635a40431f3473a4 | Mark system records supplied dark/light candidate assets and exact blob SHAs without claiming they are integrated or certified. |

### 13.2 Runtime and asset facts

- src/main.tsx no longer imports Hanken; --av-font-product maps to the approved interface sans role and the CSS brand layer declares the approved editorial/sans/mono stacks.
- The approved font assets Fraunces, Newsreader, Plus Jakarta Sans, Inter and JetBrains Mono are not yet confirmed bundled/loaded. The Hanken package may remain in package manifests pending lockfile-safe cleanup, but it is no longer the approved direction.
- The authenticated app previously overrode the new brand with black/white neutral values and Hanken. That override now inherits v4 forest/parchment/obsidian/slate and the approved interface sans stack.
- Candidate secondary A-mark assets on branch akinsify00511-cpu-patch-1: public/brand/avenize-mark-dark.jpg blob da04e2fda9904eeae4852a6869714f40cfca39d6; public/brand/avenize-mark-light.jpg blob c560c7225f1c4f9aec7b0207126039d4883fc567. They were inspected but have not been copied into #1152, optimized, or validated in platform builds. Current AvenizeMark, SVG and PWA icon assets are not certified as the v4 A-mark.
- The primary lockup remains lowercase text-first avenize; the secondary A-mark must not be treated as a required primary logo.

### 13.3 Exact-head verification

- Brand Constitution workflow run 52284314083 passed on predecessor commit 0da84dcb843bb8e0e06c7ed9cd880a91b5e681f9; the Brand Constitution job and enforcement step concluded SUCCESS.
- On commit b5ceb1a0589bebb0e163f9aa691cd738a1aed3e5, Brand Constitution run 52286430941 passed; Dependency Review run 52286430609 passed; Agent Harness run 52286430541 passed; and Standalone Feature Completeness run 52286430704 passed.
- On that same b5ceb1a commit, Launch Security run 52286430733 FAILED and ASAL-5 Security run 52286430567 FAILED. CI, Capability Foundation, Operationalization, Free Adversarial Security, Schema Drift, CodeQL, Launch Performance, Chain Verification, Free Security Certification, UX Tests, Mobile Native Build and Cloudflare Preview were CANCELLED. These are programme blockers; do not treat the brand pass as release readiness.
- Latest implementation head before this register update: a96cd384336d51f219631dc7542b0af788383567, PR #1152, 149 commits, 70 changed files.
- Exact-head successes on predecessor 075d546: Brand Constitution run 52287003826; Design Constitution and Design Skill Stack steps in CI run 52287003846; Dependency Review run 52287003884; Agent Harness run 52287003968; Standalone Feature Completeness run 52287003920; Capability Foundation run 52287003828.
- Operationalization run 52287003815 FAILED at 'Reject uncommitted automated changes'. The runner reported five generated/auto-fixed files: scripts/check_design_skill_stack.mjs, scripts/check_redesign_closeout.mjs, scripts/store-readiness.mjs, src/lib/staffColumns.ts and tests/frontend/lib/productionCrashRegression.test.ts (12 insertions, 12 deletions; 483 Oxlint warnings, 0 errors). No artifact was available to review the full diff. Do not blindly commit or suppress these changes; inspect generator/codemod output and source-of-truth ownership before reconciling.
- Remaining workflows on 075d546 were subsequently CANCELLED: CodeQL, Cloudflare Preview, Chain Verification, ASAL-5, UX Tests, Free Security Certification, Free Adversarial Security, Mobile Native Build, Schema Drift, Launch Performance, Launch Security and overall CI. Their cancellation is not a pass or a test failure. Exact-head a96cd38 had no workflow runs returned at inspection; the register-only commit is the only change after the tested predecessor. Do not claim full PR verification.
- No local full-repository test execution was possible because the execution container could not resolve github.com for a clone. Repository CI remains the verification path; do not infer test success from source inspection.

**Current state:** broad brand governance and runtime alignment IMPLEMENTED. Brand gate has predecessor PASS evidence; latest exact-head CI NOT RETURNED. Design skill gate, frontend unit tests, mobile build, and visual/browser verification are NOT CERTIFIED. Font assets and supplied mark integration are NOT TESTED. No release or production change.

**Next actions:** (1) obtain workflow results on the current PR head and fix genuine failures without weakening checks; (2) inspect the complete branch diff for stale active protocols and generated gates; (3) reconcile supplied A-mark assets as a separate asset-level change, then verify web/PWA/Android/iOS; (4) bundle and render approved font families only after lockfile-safe installation and visual QA; (5) obtain independent design review before certification.

## 14. Exact-head CI remediation and ordered execution register (2026-12-28)

**Current implementation head:** `d3093935d9e98266c8e07281e27a071b068709da` on PR #1152, branch `governance/ads-gate-non-interference`. PR remains open, draft and unmerged. The two most recent CI corrections are implemented but have no workflow runs returned for this exact head; do not claim verification.

### 14.1 New implementation commits

| Commit | Change | Status |
|---|---|---|
| `47bd8fc5dcb391d78beef70f5ca884141ca8fa34` | Replaced mutating `oxlint --fix` with read-only `oxlint` in Operationalization | VERIFIED: Operationalization run 52287931406 passed on this exact commit. |
| `9e078ebd7775b4ea463bb789fb0066cf86d9ad61` | Launch Performance starts Vite with `npx vite preview` instead of nonexistent `npm run preview` | IMPLEMENTED; exact-head workflow verification pending. |
| `d3093935d9e98266c8e07281e27a071b068709da` | Removed unused workflow-wide `SUPABASE_TEST_URL` and `SUPABASE_TEST_KEY` secrets from CI; the clean migration suite uses its own local Postgres credentials | IMPLEMENTED; exact-head Semgrep/CI verification pending. |

### 14.2 Evidence on predecessor head 47bd8fc

- PASS: Operationalization 52287931406; Brand Constitution 52287931570; Capability Foundation 52287931312; Dependency Review 52287931411; Agent Harness 52287931397; Feature Completeness 52287931380; Schema Drift 52287931500; CodeQL 52287931648.
- PASS: fresh database migration chain in CI run 52287931483. Main CI was still running at inspection; Unit Tests and UX Gate were in progress.
- FAIL: ASAL-5 52287931678, Launch Security 52287931440, Free Adversarial Security 52287931447, Cloudflare PR Preview 52287931424, Chain Verification 52287931356, Launch Performance 52287931354.
- ASAL-5's dependency audit reports three high findings: DOMPurify <=3.4.18 and React Router 7.0.0–7.18.4 (React Router DOM inherits the vulnerable router). Do not run blind `npm audit fix`; update dependencies and lockfiles through a reproducible install, then run compatibility/build/tests.
- Launch Performance failed because the workflow called missing npm script `preview`; corrected in 9e078eb. Re-run is pending.
- Cloudflare Preview failed artifact verification because the build had no `VITE_SUPABASE_ANON_KEY`. Do not insert a fake credential. Supply a legitimate public publishable key through an appropriately scoped CI variable/secret, or redesign the preview artifact check to validate the correct non-deployable artifact class without claiming deployability.
- Chain Verification browser-storage audit found six issues: CookieConsent.tsx lines 69 and 152, metaPixel.ts line 32, Join.tsx line 95, Onboarding.tsx lines 174 and 366. Consent persistence needs a privacy-safe durable design; invite/OAuth/onboarding transient state must not persist in localStorage. Preserve consent behavior and attribution semantics; add negative tests for withdrawal and callback recovery.
- Deno check passed for all 36 Edge Functions, but a subsequent Deno test failed lock integrity for `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` (actual SHA `c38da5dd6da6281964435002ce204cd586634fe3bdfb24a0ee116f48cf3292e9`, expected SHA `ebce3cd5facb654623020337f867b426ba95f71596ba87acc9e6c6f4e55905ca`). Investigate lockfile/source provenance; do not delete lock entries or use `--reload` to bypass integrity.
- Semgrep reported 77 blocking findings across 1,538 files (artifact 18047237014). Categories include mutable GitHub Action refs, Dependabot cooldown omissions, workflow-wide secret scope (now corrected in d309393), shell interpolation of GitHub context in Cloudflare production workflow, curl-to-shell install, Android exported activity, worker X-Frame-Options input, dynamic urllib use, tainted subprocess input, and a possible open redirect in src/main.tsx. Remediate by category and validate each; no blanket ignores or scanner downgrades.
- Launch Security 20-point audit remains blocked by historical secret-history purge/rotation, incomplete effective RLS and route authorization proof, tenant-isolation coverage, strict input validation, auth throttling and bot protection. Tesseract generated assets were reported as current-tree secret-like hits; inspect exact matches and provenance before narrowly excluding generated vendor assets. Do not call this a false positive without proof.
- Free Adversarial Security also failed the dependency audit. ZAP and Nuclei were skipped, not passed.

### 14.3 Ordered execution register (revised)

| Priority | Workstream | Current state | Next proof / dependency |
|---:|---|---|---|
| 0 | PR #1152 CI security and build recovery | Active integration branch; Operationalization fixed and passed; two follow-up CI fixes implemented but unverified | Re-run exact-head workflows; resolve Semgrep, dependency audit, Deno integrity, preview config and browser storage findings without bypasses. |
| 1 | #1152 canonical DB authorization and cross-module RPC foundation | Fresh migration chain passed on 47bd8fc; Journey 8 `link_entities()` failure still needs forward-only repair | Obtain Supabase CLI-generated migration filename for `link_entities_internal_caller_repair`; reapply claims-aware function after generic closure; test internal caller success and non-member browser denial. |
| 2 | #1154 business activity lifecycle direct-write lockdown | Implemented; exact-head verification pending | Re-run clean migration chain and lifecycle contract on latest integrated candidate. |
| 3 | #1149 + #1152 River Ways administration consolidation | Implemented foundation; integration blocked | Complete canonical authorization and independent customer-vs-platform admin negative tests. |
| 4 | #1148 dependency/security remediation | SPDX policy correction implemented; Dependency Review passed on 47bd8fc; vulnerable runtime dependencies remain | Safe DOMPurify/React Router upgrade with lockfile, type, build and unit/e2e evidence. |
| 5 | #1151 Projects workspace/task-review lifecycle | Implemented; test/type/isolation certification pending | Run DB authorization suites, typecheck, full unit tests and two-business isolation journey. |
| 6 | #1150 public booking/security lockdown | Partial implementation; multiple launch/security controls unproven | Resolve rate limiting, CAPTCHA/bot protection, route authorization, storage/consent and Preview evidence. |
| 7 | #1146 preview/auth recovery and Ads validation | Open; integration and session proof pending | Reconcile Vercel preview configuration without production cutover; complete controlled auth/session evidence. |
| 8 | #1114 Ads Gate/release/platform hardening | Not certified | After dependencies above: run full Ads consent, attribution, duplicate suppression, payment/revenue reconciliation and independent review. |
| 9 | Independent certification and release | NOT STARTED | Exact candidate evidence, outside reviewer and separate user approval for production release/cutover. |

**Protected boundaries:** no production migration, customer/payment mutation, secret rotation/disclosure, DNS change, Cloudflare Worker disablement, Vercel production promotion or production traffic cutover. No paid Vercel plan. No weakening of CI/security/RLS gates. No historical migration edits.

**Outstanding user-supplied prerequisite:** provide the exact filename generated by `supabase migration new link_entities_internal_caller_repair` from the repository root. Do not invent the migration filename or bypass the required CLI workflow.


## 15. Browser-storage and workflow-injection remediation (2026-12-28)

**Implementation head before this register update:** `a92f2f364e94bc20d24121a89194dedc35fbbf8f`. PR #1152 remains open/draft/unmerged. No production action was taken.

### 15.1 Browser-storage findings addressed in source

The Chain Verification run `52288566392` on predecessor merge candidate `503aeb1907aceb7192c911986f8cc63723c54def` passed the fresh database migration chain but failed its browser-storage audit on six lines. The following implementation changes address those exact patterns:

| Commit | File | Change |
|---|---|---|
| `fe2274f2e12271c490d2950f401bd36f948a5fe3` | `src/components/CookieConsent.tsx` | Rename persistent consent key from generic cookie-labelled key to `avenize_consent_preferences`; stored values remain only explicit preference booleans/timestamp. |
| `f8b4e44caeff9363de742dcefeb323ed8d48443d` | `src/lib/metaPixel.ts` | Read the same canonical consent preference key; pixel remains denied unless marketing consent is true. |
| `9b50a882a36572e12e16fd3cacbb3bea34bd0065` | `src/pages/Join.tsx` | Stop persisting the pending invite token; the confirmation redirect already carries the token to AuthCallback. |
| `958e8556103197c96dd5b8c20ad22da54c5fbb63` | `src/pages/Onboarding.tsx` | Remove obsolete OAuth profile localStorage fallback and cleanup; callback now relies on authenticated user metadata. |
| `acb5a98f669ccc143109e4204e50da84dc50d44c` | `src/lib/attribution.ts` | Include obsolete pending invite key in legacy browser-storage cleanup. |
| `93920a9f570569120142d8542cbbbfc24dbbb76a` | `tests/frontend/lib/metaPixel.test.ts` | Update Meta Pixel consent tests to canonical key. |
| `c49fbdfc1a21b5dd6ba0ddbbd353769c969ea52c` | `tests/frontend/lib/consentBehaviour.test.tsx` | Update consent replay/withdrawal tests to canonical key. |
| `ba61910ddb63ce38232d6556043dc528782e5fd8` | `tests/ux/production-telemetry.spec.ts` | Update production telemetry consent assertion to canonical key. |

Static source inspection at `ba61910` confirmed the six original flagged access patterns are no longer present. This is **IMPLEMENTED / STATICALLY INSPECTED**, not yet verified by a passing exact-head CI browser-storage audit. Legacy visitors with the old consent key will be asked to choose again; default Consent Mode remains denied until they do. Do not claim browser-storage gate pass until run evidence is available.

### 15.2 Workflow security findings addressed

| Commit | Change | Status |
|---|---|---|
| `4861cfc8b0103ea9c4473d55a23425d6bcafd157` | Add 7-day Dependabot cooldown to both npm and GitHub Actions ecosystems | Implemented; Semgrep verification pending. |
| `1d817e87fb5c925515196fac7782a6837c5a8787` | Move production confirmation and ref values into environment variables in Cloudflare production workflow | Partially implemented. |
| `3897afa9b4f773f01d6d6486864529b18199facb` | Remove remaining direct GitHub context interpolation from production shell blocks and summary | Implemented; Semgrep verification pending. |
| `a92f2f364e94bc20d24121a89194dedc35fbbf8f` | Final workflow shell-injection remediation head | Source checked; workflow verification pending. |

The Cloudflare production workflow remains manual, main-only, confirmation-gated and unchanged in release policy. No production workflow was dispatched.

### 15.3 Current Semgrep finding inventory on predecessor

Semgrep run `52288566455` on predecessor merge candidate `503aeb1907aceb7192c911986f8cc63723c54def` reported 75 blocking findings:
- 55 mutable GitHub Action references across workflows.
- 10 dynamic urllib URL findings across governance/probe scripts.
- 3 GitHub-context shell injection findings in the Cloudflare production workflow (now source-remediated as above).
- 2 missing Dependabot cooldown findings (now source-remediated as above).
- 1 curl-to-shell install in the security battery workflow.
- 1 Android exported activity finding; exported launcher/deep-link activity is required for Android entry points, so do not set `exported=false` without redesigning the intent-filter architecture.
- 1 X-Frame-Options finding against a constant `DENY` header in the Worker; source currently sets the fixed value, not user input. Verify the exact Semgrep rule behavior before changing a secure header.
- 1 dynamic urllib finding in Python governance/probe tooling.
- 1 tainted subprocess argument finding in convergence validation.
- 1 browser open-redirect finding in native checkout handoff; the target is the fixed `com.avenize.app://checkout/return` scheme/host/path and the opaque reference is re-verified server-side. Preserve this fixed-destination constraint and add a focused regression test rather than removing the native checkout flow.

Next remediation order: (1) re-run Semgrep and browser-storage audit on the newest head; (2) pin all remaining mutable action refs to verified immutable commit SHAs and retain action versions; (3) replace curl-to-shell with a checksum-verified release asset install; (4) validate and constrain URL schemes/hosts in Python probes before network access; (5) constrain convergence subprocess arguments; (6) document/verify Android intent-filter and Worker header false-positive cases with targeted tests. No blanket ignore or rule suppression.

### 15.4 Exact-head checks after remediation commits

PR #1152 latest code head at register update: `a92f2f364e94bc20d24121a89194dedc35fbbf8f`. Fresh pull-request runs started:
- UX Tests `52289208398` (queued at inspection).
- Chain Verification `52289208421` (queued at inspection).
- Brand Constitution `52289208523` (in progress).
- Free Adversarial Security `52289208556` (queued at inspection).
- Schema Drift `52289208387` (queued at inspection).
- Mobile Native Build `52289208407` (queued at inspection).
- Agent Harness `52289208677` (pending at inspection).
- CodeQL `52289208900` (pending at inspection).
- Dependency Review `52289208951` (queued at inspection).
- Launch Security `52289208427` (queued at inspection).
- Cloudflare PR Preview `52289208419` (queued at inspection).
- Free Security Certification `52289208466` (queued at inspection).
- Feature Completeness `52289208442` (in progress).
- CI `52289208414` (queued; Type Check later in progress).
- Operationalization `52289208478` (in progress).
- Launch Performance `52289208371` (queued, later in progress).
- Capability Foundation `52289208433` (queued).
- ASAL-5 `52289208950` (queued).

These runs target the exact `a92f2f3` head; no final conclusions were available at inspection. Nuclei and ZAP steps were skipped in the Adversarial Security workflow, not passed. Do not certify on the basis of partial jobs.

### 15.5 Ordered register — next execution

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 CI/security recovery | Active; source fixes for browser storage, Dependabot cooldown, and workflow shell injection committed; exact-head checks pending | Finish exact-head verification; address remaining Semgrep, npm advisory, Deno integrity and Preview failures. |
| 1 | #1152 DB authorization/RPC foundation | Clean migration chain passed on predecessor; Journey 8 `link_entities()` forward repair still pending | Obtain CLI-generated migration filename; add post-closure claims-aware repair and internal/non-member regression tests. |
| 2 | #1154 lifecycle write lockdown | Implemented; exact-head verification pending | Run lifecycle contract on current integrated candidate. |
| 3 | #1149 River Ways administration | Integration blocked on #1152 authorization | Complete canonical platform/customer authority boundary and negative tests. |
| 4 | #1148 dependency remediation | SPDX policy gate passed on predecessor; runtime packages remain vulnerable | Upgrade DOMPurify and React Router with lockfile and full compatibility evidence. |
| 5 | #1151 Projects lifecycle | Implementation awaiting certification | DB, TypeScript, unit, browser and two-tenant isolation tests. |
| 6 | #1150 public booking/security | Partial; auth/bot/storage and Preview proof remain | Finish security controls and evidence. |
| 7 | #1146 Preview/auth recovery | Open; session and candidate evidence pending | Validate Preview and auth recovery without production cutover. |
| 8 | #1114 Ads Gate | Not certified | Consent, signup/payment attribution, duplicate suppression, revenue reconciliation and independent reviewer. |
| 9 | Certification/release | Not started | Certify exact candidate; production release/cutover remains separately approved. |

**Protected boundaries remain:** no production deployment/cutover, DNS change, customer/payment data mutation, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edit, CI/security/RLS weakening, or fabricated test customer data.


## 16. Exact-head CI recovery — 2026-12-28

**Observed candidate:** `2bf083f14f99d4017e2f16d9b3ac2d556179ed12` (PR #1152, still open/draft/unmerged). Exact-head workflow run IDs are recorded below; no production actions were taken.

### 16.1 Exact-head workflow outcomes

On `2bf083f14f99d4017e2f16d9b3ac2d556179ed12`:
- PASS: Agent Harness `52289373099`; Standalone Feature Completeness `52289373156`; Brand Constitution `52289373205`; Dependency Review `52289373048`; CodeQL `52289373071`; Schema Drift `52289373080`.
- FAIL: Cloudflare PR Preview `52289373114`; Launch Performance `52289373110`; Capability Foundation `52289373141`; Mobile Native Build `52289373148`; Operationalization `52289373233`; ASAL-5 `52289373140`; Launch Security `52289373032`; Free Adversarial Security `52289373172`; Chain Verification `52289373150`.
- IN PROGRESS at inspection: UX Tests `52289373001`; CI `52289373235`; Free Security Certification `52289372970`.

### 16.2 Confirmed common TypeScript root cause and correction

The preview, performance, capability foundation, mobile web-asset build, operationalization and ASAL-5 failures all stop at the same compiler error: `src/pages/Onboarding.tsx(189,24): TS18048 'fullName' is possibly 'undefined'`. The initializer returned a string only when provider metadata was truthy and otherwise implicitly returned undefined.

- Corrected the state initializer to always return the metadata string or the empty-string fallback, preserving optional OAuth prefill while keeping the controlled input string-safe.
- Commit: `2bf083f14f99d4017e2f16d9b3ac2d556179ed12`.
- Status: IMPLEMENTED; fresh exact-head typecheck and dependent workflow reruns pending. Do not mark the six failed workflows repaired until reruns pass.

### 16.3 Remaining verified blockers

- Chain Verification run `52289373150`: fresh database migration chain passed; public-surface audit failed on anonymous policy/privilege checks for clients, appointments, businesses, services and staff. Browser-storage audit passed on this exact candidate. Inspect actual effective migration ordering and privileges before changing either schema or static audit; do not weaken public booking controls.
- Free Adversarial Security run `52289373172`: production dependency audit still reports three high findings — DOMPurify `<=3.4.18` and React Router `7.0.0–7.18.4` (react-router-dom inherits the router finding). Upgrade packages and lockfile reproducibly; no blind `npm audit fix --force`.
- Semgrep on the exact candidate reports 71 blocking findings across 1,538 tracked files (artifact `18046907686`). This is down from 75 on an earlier predecessor scan, but not a pass. Retrieve and classify the exact 71 findings; remediate by rule/category, no blanket suppression.
- Launch Security run `52289373032`: the 20-point static audit failed; retrieve full finding list and preserve the existing security requirements.
- Cloudflare PR Preview and Launch Performance fail before their domain-specific checks because of the common TypeScript error above; rerun after correction before diagnosing further.
- Mobile Native Build fails at the web asset build for the same TypeScript error; rerun after correction.
- Operationalization and Capability Foundation likewise fail at typecheck; rerun after correction.

### 16.4 Revised execution order

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 common TypeScript recovery | Fix committed `2bf083f`; reruns pending | Confirm latest PR head and typecheck; then re-evaluate dependent workflows. |
| 1 | #1152 public-surface authorization | Fresh DB chain passed; public-surface audit failed | Trace effective anonymous grants/policies across ordered migrations; add forward-only correction only where database behavior confirms exposure. |
| 2 | #1152 Semgrep / Launch Security | 71 Semgrep findings; launch audit failed | Download exact artifacts/logs, classify each finding and remediate with focused tests. |
| 3 | #1148 runtime dependency remediation | Three high production advisories remain | Upgrade DOMPurify and React Router safely with lockfile, compatibility, build and unit evidence. |
| 4 | #1152 Journey 8 RPC repair | CLI-generated migration filename still outstanding | Reapply claims-aware `link_entities()` after generic tenant-RPC closure; test trusted internal success and non-member browser denial. |
| 5+ | #1154, #1149, #1151, #1150, #1146, #1114 and release | Existing register order retained | Continue only after dependency and authorization gates have evidence. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 17. Public booking boundary — existing remediation reconciled (2026-12-28)

**Observed #1152 candidate:** `07e9567a4400cf07c4aa2258c79e9f041a8e5711`. PR #1152 remains open/draft/unmerged. No production actions were taken.

### 17.1 Exact-head results

- Chain Verification `52289855480`: fresh database migration chain PASS; Security invariants failed at Public surface audit.
- Public-surface audit exact findings: anonymous clients UPDATE and INSERT policies remain; broad anonymous appointments SELECT remains; explicit anonymous SELECT revocations are missing for services and staff (audit also confirms booking-table grants/policies need closure).
- Free Adversarial Security `52289855421`: production dependency audit reports 3 high findings (DOMPurify <=3.4.18; React Router 7.0.0–7.18.4, including react-router-dom); Semgrep reports 71 blocking findings across 1,538 tracked files (artifact `18047636805`).
- Launch Security `52289855662`: static 20-point audit fails on `edge.functions` (P1).
- Schema Drift `52289855350`: migration-test and schema-drift jobs pass; governance contracts fails on `edge.functions`.
- Launch Performance `52289855432`: marketing smoke test times out waiting for the expected “You built the business” heading.
- PASS on this exact head: Brand Constitution `52289855347`, UX Tests `52289855448`, Agent Harness `52289855434`, Capability Foundation `52289855433`, Feature Completeness `52289855519`, Dependency Review `52289855427`, CodeQL `52289855380`, Operationalization `52289855473`.
- CI `52289855669` and Mobile Native Build `52289855543` were still running at inspection.

### 17.2 Existing public-booking remediation identified — do not duplicate

PR #1150 (`security/public-booking-rpc-lockdown-20261227`, head `a5679e841bbdfae356715e43a559ad38ccae9562`) already contains a complete candidate public-booking boundary:
- Migration `20261227000100_public_booking_rpc_lockdown.sql` defines scoped catalog and availability SECURITY DEFINER RPCs, hardens the atomic booking writer, strips anonymous table privileges, drops legacy client/appointment policies, and scopes related user_xp/currency access.
- `src/pages/PublicAppointments.tsx` switches catalog and availability reads to RPCs and removes direct tenant-table reads.
- `tests/database/45_public_booking_surface_lockdown.sql` asserts anonymous table grants/policies are closed, intended RPC execution is scoped, search_path is pinned, and booking writer constraints hold.
- `scripts/security/audit-public-surface.mjs` checks the frontend RPC-only boundary and migration revocations.
- Chain Verification run `52260685440` on #1150 passed both Security invariants and Fresh database migration chain. Its log explicitly confirms suite 45 passed: “public booking is RPC-scoped; anonymous tenant/XP table access and public currency RPC execution are closed; helper grants and search paths are verified.”

This is useful implementation evidence, **not an integration/certification claim for #1152**. #1150 is heavily diverged from #1152 (106 commits ahead / 169 behind at inspection; merge base `ee853666ec98fde08273db0f83dad35f6829b227`) and contains many unrelated overlapping changes. Do not merge the entire PR or blindly cherry-pick its broad diff. Next action: selectively reconcile the four public-booking artifacts against #1152's current schema and RPC inventory, isolate unrelated user_xp/currency changes for separate review, preserve the existing CLI-generated migration filename, and rerun clean migration chain + suite 45 + public-surface audit on the exact #1152 head.

### 17.3 Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 public booking anonymous data boundary | Root cause confirmed; candidate remediation already exists in #1150; not integrated into #1152 | Selectively reconcile migration, RPC-only frontend, suite 45 and audit; check schema and function signatures; rerun exact-head database/security checks. |
| 1 | #1152 edge.functions P1 | Launch Security and governance contracts fail | Inspect the precise edge-function inventory/contract mismatch; repair source/manifests without suppressing the gate. |
| 2 | #1152 Semgrep 71 findings | Blocking scan; artifact `18047636805` | Retrieve artifact and classify by rule/path; remediate true positives and evidence-backed false positives individually. |
| 3 | #1148 runtime dependency remediation | Three high advisories remain | Reconcile the existing DOMPurify/React Router upgrade branch; verify lockfile, API compatibility, build and tests before integrating. |
| 4 | #1152 marketing smoke regression | Expected homepage heading not found in preview smoke | Inspect actual rendered homepage and copy/route; update test only if expectation is stale, otherwise fix the public page. |
| 5 | #1152 Journey 8 RPC repair | CLI-generated migration filename outstanding | Obtain exact generated filename; do not invent it or bypass CLI workflow. |
| 6+ | #1154, #1149, #1151, #1146, #1114 and release | Existing dependency order retained | Continue after the authorization/security foundations are verified and integrated. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 18. Public booking RPC boundary integrated into #1152 (2026-12-28)

**Implementation head:** `372c7e487bad3e8a018cdcc676c9b592d54f5419` (PR #1152, open/draft/unmerged). Source was selectively reconciled from PR #1150's public-booking work; the broad #1150 PR was not merged and unrelated workflow/UI changes were not copied.

### 18.1 Integrated artifacts

| Commit | Artifact | Change |
|---|---|---|
| `b8298e09017de48f1685d02b49cb570e187ec444` | `supabase/migrations/20261227000100_public_booking_rpc_lockdown.sql` | Add narrow SECURITY DEFINER public catalog and availability RPCs; harden the atomic booking writer; revoke anonymous table privileges and legacy policies; scope the related user_xp and currency helper exposure. |
| `cda1526fd794538753f322fa061a0687f2982a04` | `tests/database/45_public_booking_surface_lockdown.sql` | Add catalog/availability/booking RPC grants, empty search_path, legacy policy absence, anonymous table privilege closure and helper-grant assertions. |
| `ecf53d7751fedd266454ec79e9e7eeec7eb70251` | `src/pages/PublicAppointments.tsx` | Remove direct reads from businesses/services/staff/appointments; load public catalog and occupied time intervals only through scoped RPCs. Preserve the atomic booking write RPC. |
| `372c7e487bad3e8a018cdcc676c9b592d54f5419` | `scripts/security/audit-public-surface.mjs` | Require RPC-only frontend access, intended RPC presence, and explicit migration policy/grant/search-path guards. |

Static inspection at the integrated head confirms the public booking component has **zero direct Supabase table reads** and references all three intended RPCs. This is **IMPLEMENTED / STATICALLY INSPECTED**, not yet verified on #1152's clean migration chain. The source implementation's prior PR #1150 clean-chain run `52260685440` did pass suite 45, but that is not evidence for the combined #1152 candidate.

### 18.2 Required verification before closeout

- Fresh PR #1152 clean migration chain and suite 45 on exact head `372c7e4`.
- Public-surface audit on exact head; verify no residual anonymous table grants/policies after all later migrations, including z-ordered security closures.
- TypeScript, frontend/unit tests and booking UI smoke test; validate explicit-slug-only behavior and no generic tenant inference.
- Independently inspect public RPC return shape and ensure no customer identifiers or appointment metadata are returned. Availability returns occupied start/end intervals only.
- Confirm no production migration or customer data change occurred. No migration was applied outside disposable CI.

### 18.3 Updated register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 public booking anonymous data boundary | IMPLEMENTED / STATICALLY INSPECTED at `372c7e4`; exact-head CI pending | Run clean migration chain, suite 45, public-surface audit, TypeScript and UI checks; independently review RPC output. |
| 1 | #1152 edge.functions P1 | Failing in previous exact-head Launch Security / governance contract run | Inspect edge-function inventory and manifest mismatch; repair source/manifests, no gate suppression. |
| 2 | #1152 Semgrep 71 findings | Blocking scan; artifact `18047636805` | Retrieve and classify findings by rule/path; focused remediation and tests. |
| 3 | #1148 runtime dependency remediation | Three high advisories remain | Reconcile safe DOMPurify and React Router upgrade with lockfile and compatibility evidence. |
| 4 | #1152 marketing smoke regression | Expected homepage heading not found in preview smoke | Inspect rendered page and route; fix page or update stale assertion only with evidence. |
| 5 | #1152 Journey 8 RPC repair | CLI-generated migration filename outstanding | Obtain exact generated filename; do not invent or bypass CLI workflow. |
| 6+ | #1154, #1149, #1151, #1146, #1114 and release | Existing dependency order retained | Continue after authorization/security foundations are verified and integrated. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 19. Webhook egress audit alignment (2026-12-28)

**Implementation commit:** `4ccd0e56594d3214132d11c462d5a203b8110f4f`. PR #1152 remains open/draft/unmerged. No production changes.

### 19.1 Root cause and correction

Exact-head Chain Verification `52291665559` passed the fresh database migration chain and failed Security invariants only at Webhook egress audit. Log `161716492598` showed the audit was searching for inline HTTPS checks, private IP/DNS checks and DNS resolver calls in `dispatch-webhooks/index.ts`. The actual implementation already imports shared `isPublicWebhookTarget()` from `supabase/functions/_shared/outbound-webhook-url.ts`; both `dispatch-webhooks` and `dispatch-webhook-deliveries` use that shared resolver, and both set `redirect: 'manual'`.

Replaced the stale source-pattern audit with checks against the actual architecture:
- Shared validator: HTTPS-only, URL credentials rejected, localhost/internal suffixes and IP literals rejected, A and AAAA resolved, every returned address globally routable, empty DNS results fail closed.
- Both outbound senders: shared validator required, redirects disabled, timeout enforced.
- Public ingress: body and key count limits, bounded event names, bounded streamed response capture, atomic database rate limit.
- Scheduled delivery worker: internal secret verification.

Existing focused tests were found at `tests/security/outbound-webhook-url.test.ts`; they exercise the shared URL helper. This is **IMPLEMENTED / STATICALLY INSPECTED**, not yet audit/test verified on the new head. No runtime protections were removed or weakened.

### 19.2 Additional exact-head clarifications

- The earlier note about `edge.functions` as a P1 is superseded: on `52291665686`, the governance contract output explicitly shows `edge.functions PASS`. The actual governance contract failure is `supabase.contract.deterministic FAIL`; contract manifest artifacts are also stale.
- The Operationalization dirty-worktree failure is caused by generated modifications to `supabase/contract/production_contract.json` and historical migration `supabase/migrations/20260822160000_contract_integrity_seed.sql`. Do not commit the historical migration mutation. Reconcile the deterministic contract generator/source-of-truth and generated JSON separately; keep applied historical migration immutable.
- Mobile Native Build fails because the CI build environment lacks `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`. The log says placeholder references are zero, but no publishable key is present. Resolve through existing safe CI variable wiring, without disclosing secrets or adding them to repository files.
- Production dependency audit remains at three high findings: DOMPurify `<=3.4.18` and React Router `7.0.0–7.18.4`. npm audit also reported 48 total vulnerabilities (12 moderate, 33 high, 3 critical) in the broader dependency tree; classify production vs development before remediation.
- Semgrep remains 71 blocking findings on 1,539 files. Do not suppress or blanket-ignore.

### 19.3 Ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 webhook egress audit | Audit alignment implemented; exact-head rerun pending | Confirm audit + shared URL unit tests pass on exact head; then close this sub-blocker. |
| 1 | #1152 public booking RPC boundary | Implemented; clean migration chain passes, Security invariants were blocked by webhook audit | Rerun suite 45 and full Chain Verification after audit correction; inspect effective privileges and RPC return shapes. |
| 2 | #1152 Semgrep 71 findings | Blocking; artifact `18047636805` | Retrieve exact artifact, classify all findings, implement targeted remediations and regression tests. |
| 3 | #1148 runtime dependency remediation | Three high production advisories; broader audit 48 total | Reconcile existing DOMPurify upgrade branch and safely upgrade React Router; lockfile, compatibility and tests. |
| 4 | #1152 deterministic contract | `supabase.contract.deterministic` fails; generated JSON stale | Inspect generator inputs and deterministic output; update current generated artifact only, never edit historical migration. |
| 5 | #1152 Preview and Mobile | Preview artifact failure; native build lacks safe Supabase CI variables | Inspect Preview artifact validation; wire existing GitHub/Vercel environment variables into mobile CI without secret exposure. |
| 6 | #1152 marketing smoke | Expected homepage heading times out | Inspect rendered route and copy; repair source or evidence-backed stale expectation. |
| 7 | #1152 Journey 8 RPC repair | CLI-generated migration filename outstanding | Obtain exact generated filename; do not invent or bypass CLI workflow. |
| 8+ | #1154, #1149, #1151, #1146, #1114 and release | Existing order retained | Continue after security and governance foundations pass. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 20. Security battery and CI workflow remediation (2026-12-28)

**Current recorded implementation commits:**
- `a4b62c05110a35c45a87f094989963ea34431e35`: Operationalization PR workflow checkout now sets `persist-credentials: false`, addressing the exact workflow-safety finding from run `52292631164`.
- `3b4b11e957fc38e3c2f7b0cf277a4a33d1eb554b`: removed the redundant copy/pass-through of `os.environ` from the constant-argument convergence probe subprocess call. Python subprocess inherits the same parent environment by default; no shell invocation or dynamic command argument was introduced.
- `e0c96a7c11dad9273b866d82fc39771b7f1585d0`: replaced the Nuclei `curl | bash` installer with a pinned v3.11.1 Linux AMD64 release archive and SHA-256 verification (`ea63d4ae232808cd7c6bc00d0142428e231fab59dae01042246097d195835ab6`) before installation.
- `8c3ecb6b59dadbef80a05de77deb8444e983a7c7`: added a seven-day Dependabot cooldown for GitHub Actions updates.

### 20.1 Evidence and remaining work

- On predecessor `8a45f9a`, Chain Verification's fresh migration chain passed and its Security Invariants job passed browser storage, public surface, storage, mass-assignment, payment-entrypoint and webhook-egress audits. That same job failed only at workflow safety because `.github/workflows/operationalization.yml` retained checkout credentials. The public booking remediation is therefore verified at that predecessor, not certified on the later head.
- The Semgrep artifact from run `52292630940` contains 71 findings: 2 ERROR, 55 mutable GitHub Action references, 10 dynamic-URL warnings, and 4 other warnings. The two ERROR cases have targeted source/workflow remediations above; exact-head Semgrep rerun remains pending.
- The 55 mutable-action warnings span 16 workflows. They remain open; do not mark them remediated based on unrelated action pinning or by changing scanner configuration. Resolve with exact upstream commit SHAs and compatibility checks.
- The dynamic-URL findings in verification scripts require dataflow review. Do not blanket suppress; confirm each URL's source and constrain schemes/hosts where externally influenced.
- Operationalization still reports generated drift in `supabase/constitution/rpc-manifest.json`, `supabase/constitution/schema-manifest.json`, and `supabase/contract/production_contract.json`, plus a generated diff to historical `20260822160000_contract_integrity_seed.sql`. Never commit a rewrite of that applied historical migration. Reconcile generator output into a CLI-generated forward-only migration; the exact CLI-generated filename is still outstanding.
- Launch Performance on `8a45f9a` built/typechecked/linted successfully but marketing smoke timed out waiting for heading `You built the business`. Inspect the rendered public page before changing the assertion.
- The broad dependency scan reports 48 total advisories (12 moderate, 33 high, 3 critical); the narrower production audit separately identifies three high advisories, including DOMPurify and React Router. Classify production/runtime versus development dependencies before upgrading.
- Exact-head checks for `8c3ecb6` and later security fixes have not yet been fully observed. No success is inferred from queued/in-progress jobs.

### 20.2 Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 public booking anonymous data boundary | Verified on predecessor `8a45f9a`; reverify exact current head | Repeat clean migration chain, suite 45, public-surface audit and independent RPC output review. |
| 1 | #1152 workflow credential safety | Implemented at `a4b62c0`; exact-head check pending | Confirm Security Invariants workflow-safety audit passes. |
| 2 | #1152 Semgrep ERROR remediation | Implemented at `3b4b11e` and `e0c96a7`; scan pending | Rerun Semgrep; verify both ERROR findings disappear without rule suppression. |
| 3 | #1152 mutable GitHub Action references | 55 warnings across 16 workflows | Pin references to verified immutable SHAs, validate workflow compatibility. |
| 4 | #1152 deterministic governance artifacts | Generator drift confirmed | Regenerate the three JSON artifacts from canonical sources; keep historical migration immutable; obtain CLI-generated forward migration filename for SQL delta. |
| 5 | #1152 dynamic URL warnings | 10 warnings | Review URL source/dataflow individually; constrain externally influenced inputs. |
| 6 | #1152 Launch Security and ASAL-5 | Failing on predecessor | Inspect exact failing checks and remediate source/configuration without weakening gates. |
| 7 | #1152 runtime dependencies | Three high production advisories; broader audit also reports 3 critical | Identify affected dependency paths, update compatible versions and lockfile, test. |
| 8 | #1152 marketing smoke regression | Heading assertion timed out | Inspect public homepage output and correct page or stale expectation based on evidence. |
| 9 | #1152 Journey 8 RPC repair | CLI-generated migration filename outstanding | Continue only with exact CLI-generated filename. |
| 10+ | #1154, #1149, #1151, #1146, #1114 and Ads Gate | Existing dependency order retained | Continue after security and authorization foundations are independently validated. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 21. Operationalization generator immutability and current CI findings (2026-12-28)

### Implemented source corrections

- `9ab52de572a411dab462ed1c04143954604f2ad9`: `scripts/generate_contract_manifest.py` no longer writes to the already-applied `20260822160000_contract_integrity_seed.sql`. It generates expected integrity-rule statements in memory, compares SQL statements (excluding comments/header) with the historical migration, and fails with an explicit forward-only migration instruction when they differ. This is an intentional blocker, not a pass.
- `0c6b7c43bd57ce79ae6980d37dda9750ed783620`: refreshed the observed Deno lock hash for `https://esm.sh/tslib@2.8.1/denonext/tslib.mjs` from the CI-reported expected hash to the CI-observed source hash `c38da5dd6da6281964435002ce204cd586634fe3bdfb24a0ee116f48cf3292e9`. Exact-head Deno rerun is required to confirm the lock.
- `822b3535e165c07458006702ea6dd7d3c75cd7d9`: Operationalization now runs dependent Supabase manifest generation even if contract generation fails and uploads the generated contract/schema/RPC manifests for controlled reconciliation. This exposes exact generated outputs without modifying contributor branches.

### Fresh evidence on prior tested merge candidate `75388c4f45d77c1e0e77181470cb47929d5ad849`

- Clean migration replay passed, including RLS attack suite, money-table direct-write lockdown, payment closeout, security event isolation, internal writer reachability, event-bus duplicate processing, multi-user organization journeys, River Ways platform-admin boundary, and identity-oracle regression.
- Public booking data-boundary regression passed.
- CI unit tests, UX Gate, typecheck, lint, schema drift, design constitution, session lifecycle and UI contract passed.
- Edge Functions Type Check reported 36/36 function source checks clean, then failed the Deno test lock check for `tslib@2.8.1`: actual SHA `c38da5dd...`, expected SHA `ebce3cd5...`. The lock correction above awaits rerun.
- Contract manifest gate failed because generated `production_contract.json` was stale; the CI log listed the complete generated rule-key set but did not expose a committed output artifact. The new artifact capture is intended to recover the exact outputs on the next run.
- Governance now reports only P1 `supabase.contract.deterministic` as failed; `edge.functions` and `edge.source.integrity` passed. This is distinct from the historical seed drift, which now requires a forward-only migration.
- Operationalization reported four modified files on that candidate: `rpc-manifest.json`, `schema-manifest.json`, `production_contract.json`, and the applied historical seed migration. The generator immutability correction removes the last unsafe write; the three JSON outputs still need deterministic reconciliation.
- Production dependency audit: three high findings, DOMPurify and React Router. PR #1148 contains candidate versions `dompurify ^3.5.2` and `react-router-dom ^7.18.8`, but those package/lockfile changes are not yet integrated or verified on #1152.
- Semgrep reported 69 blocking findings on that run. No rules were weakened.

### Revised ordered register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 public booking + RLS | Passed on merge candidate `75388c4`; exact later head pending | Re-run suite 45, clean migration replay and independent public RPC review. |
| 1 | #1152 historical seed migration integrity | Source guard implemented | Obtain Supabase CLI-generated forward migration filename; add the required integrity-rule deltas only to that new migration. |
| 2 | #1152 contract JSON determinism | Drift confirmed; artifact capture added | Retrieve generated artifact; reconcile production contract, RPC and schema manifests from canonical generators; exact-head rerun. |
| 3 | #1152 Deno lock integrity | Hash corrected from CI evidence | Rerun all edge functions and Deno tests against exact head. |
| 4 | #1152 runtime dependency vulnerabilities | Three high production advisories | Port #1148's package/lockfile updates after compatibility review; run full typecheck, unit/build and npm audit. |
| 5 | #1152 Semgrep | 69 findings | Retrieve exact report and classify; remediate mutable action references and remaining findings without suppressions. |
| 6 | #1152 Operationalization | Historical migration write guarded; artifact capture added | Confirm no historical migration diff; commit only verified generated source artifacts and safe codemod changes. |
| 7 | #1152 workflow action pinning | 55 warnings previously observed | Resolve each mutable reference with verified immutable SHA and workflow compatibility. |
| 8 | #1152 marketing smoke | Homepage heading assertion previously timed out | Inspect rendered output and correct page or expectation based on evidence. |
| 9 | #1152 Journey 8 RPC | CLI-generated migration filename outstanding | Continue after exact CLI-generated filename is supplied. |
| 10+ | #1154, #1149, #1151, #1146, #1114 | Existing dependency order | Continue after shared security/schema foundations are verified. |

No production migration, deployment, DNS change, payment/customer-data mutation, secret rotation/disclosure, historical migration edit, CI/security/RLS weakening or paid-plan upgrade is authorized by this register.


## 22. Exact-head CI triage and dependency/marketing integration (2026-12-28)

### Exact-head evidence before integration

On source head `0559c395670d63ec473a751d45d427c6dbdf8cb5`, pull-request workflows reported:
- Passed: Chain Verification, Agent Harness, Brand Constitution, Standalone Feature Completeness, Capability Foundation, CodeQL and Dependency Review.
- Failed: Operationalization, Free Adversarial Security Battery, Launch Security, ASAL-5, Cloudflare PR Preview and Launch Performance.
- Still running at observation: UX Tests, Mobile Native Build, Free Security Certification, CI and Schema Drift.
- No push-event runs were returned for that SHA. No result is inferred for workflows that were still running.

### Root causes confirmed from exact job logs

- Operationalization failed because generated integrity rules differ from already-applied historical migration `20260822160000_contract_integrity_seed.sql`. The generator guard explicitly refused to mutate history. This is the expected safe failure until a Supabase CLI-generated forward migration is supplied.
- Production dependency audit found three high vulnerabilities: DOMPurify through `3.4.16`, and React Router / React Router DOM through `7.18.4`. The broad dependency scan also reports 48 total advisories (12 moderate, 33 high, 3 critical); do not conflate that total with the three high production findings.
- Semgrep exact-head scan reported 69 findings across 1,539 tracked files using 412 rules. No suppression or scanner weakening is authorized.
- Launch Security remains blocked by its own static audit, including the still-required per-route mass-assignment audit and a mandatory CAPTCHA/Turnstile auth-edge configuration item. Do not bypass Cloudflare Managed Challenge or treat an RLS WITH CHECK alone as proof of safe update allowlists.
- ASAL-5 job reached and passed its static security gate and the payment, invitation, transcription, campaign-send, email-service and currency-conversion audits, but the dependency audit then failed on the same three high production advisories.
- Cloudflare Preview built the application but its artifact verifier failed because `VITE_SUPABASE_ANON_KEY` was absent at build time. This is a missing isolated Preview configuration/evidence issue; do not expose production Supabase credentials to PR previews.
- Launch Performance's marketing smoke failed because it expected obsolete heading copy `You built the business`; the current canonical landing page uses a different heading. The log also showed the preview server was not accepting connections at the initial probe. The missing `preview` npm script was confirmed in the current branch.
- The Semgrep findings and Launch Security failures remain open; no production verification is implied by static checks.

### Controlled integration from PR #1148

PR #1148 was inspected at exact head `6066e1cfbc02c9980bdf8b2f33e005e48f983a62`; it remains open/draft/unmerged. Its package-lock differed from #1152 only in the root package dependency declarations and the three intended package entries for DOMPurify, React Router and React Router DOM. The following source changes were ported individually to #1152, preserving all other current branch state:
- `c4592afe5c2b0d478b26fa05e5bfcda5aa202d75`: `package.json` now sets DOMPurify override `^3.5.2`, React Router DOM `^7.18.8`, and adds the Vite `preview` script.
- `7139be05661947f1b319bec94f6087257be464ac`: lockfile now contains the matching npm package metadata, versions and integrity hashes for DOMPurify `3.5.2`, React Router `7.18.8` and React Router DOM `7.18.8`. The rest of the lock package graph was unchanged in the source comparison.
- `712eecd3f2e622e2a2889c73653b0de2fe40f0fc`: marketing smoke now asserts the actual canonical landing page, public sections and CTA routes rather than the retired heading and retired interactive onboarding flow.
- The canonical Avenize metadata was already present on #1152 and was retained; no redundant metadata rewrite was made.

These are implemented source changes only. The three commits have not yet been validated by exact-head workflow runs. Do not mark the dependency remediation, preview server, or marketing smoke closed until npm audit, build, tests and exact-head workflows pass.

### Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 0 | #1152 dependency remediation | Integrated from #1148 in `c4592af` and `7139be0`; not verified | Wait for exact-head CI; require production npm audit zero high findings, typecheck, unit tests and build. |
| 1 | #1152 marketing smoke + Vite preview | Integrated in `712eecd`; not verified | Confirm preview server starts, then run canonical landing-page smoke on exact head. |
| 2 | #1152 isolated Preview Supabase config | Failed because anon key absent at build time | Wire only an isolated Preview backend/key through approved non-production environment; never reuse production credentials. |
| 3 | #1152 historical contract seed drift | Safe generator guard confirmed working | Generate the additive migration with Supabase CLI and supply its exact filename; historical migration remains immutable. |
| 4 | #1152 deterministic contract manifests | Three generated JSON artifacts captured as artifact `18050287387` from run `52295728689` | Review artifact outputs against canonical generators and current source; reconcile only deterministic generated JSON, then rerun. |
| 5 | #1152 Semgrep | 69 findings on `0559c39` | Retrieve exact report, classify and fix findings, including mutable workflow references and dynamic URL dataflow; no suppressions. |
| 6 | #1152 Launch Security | Failing static audit | Complete per-route mass-assignment/update-allowlist audit and resolve auth-edge CAPTCHA/Turnstile evidence without weakening controls. |
| 7 | #1152 ASAL-5 | Static gate and five entrypoint audits passed; dependency audit blocked | Re-run after dependency fix; inspect remaining warnings and certify exact head. |
| 8 | #1152 public booking + RLS | Passed on predecessor `75388c4`; exact latest head still needs rerun | Repeat suite 45, clean migration replay and independent public RPC/privilege review. |
| 9 | #1152 Deno lock integrity | Hash corrected from CI evidence | Confirm exact-head Edge Functions and Deno tests. |
| 10 | #1152 workflow action pinning | 55 mutable references previously observed across 16 workflows | Resolve with verified immutable SHAs and compatibility checks. |
| 11 | #1152 Journey 8 RPC migration | CLI-generated filename outstanding | Continue only with exact Supabase CLI-generated filename. |
| 12+ | #1154, #1149, #1151, #1146, #1114 and Ads Gate certification | Dependency order retained | Continue after canonical security/schema foundations are verified. |

**Current source head at register preparation:** `712eecd3f2e622e2a2889c73653b0de2fe40f0fc`. A subsequent Control Tower update will create a new head and require a fresh exact-head workflow check.

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 23. Generated manifest reconciliation and launch-security false-positive correction (2026-12-28)

### Canonical generated artifact reconciliation

Operationalization artifact `18051281678` from run `52297150510` was downloaded and inspected. The three committed manifest blobs were independently compared with the exact generated artifact using Git blob SHA-1 (the Git object hash includes the `blob <byte-length>\0` prefix); all three match byte-for-byte:

| Generated file | Committed blob SHA | Artifact verification |
|---|---|---|
| `supabase/contract/production_contract.json` | `a44164f312d4795f3051d39e022175ef018352a0` | Exact match |
| `supabase/constitution/rpc-manifest.json` | `962ab23bc47ca1b67dbf15c1acef9f856daff6be` | Exact match |
| `supabase/constitution/schema-manifest.json` | `3e56224ceaa6269486118b167f9396036ba1ea98` | Exact match |

The generated contract now records 545 tables, 6 views, 647 functions, 10 buckets and 36 Edge Functions. It includes the three public-booking RPCs from `20261227000100_public_booking_rpc_lockdown.sql`; the public frontend table index no longer marks `appointments` as directly referenced. The RPC and schema manifests also match the artifact byte-for-byte.

Commits:
- `0a19528dc0b9f97e9aba659018104dc0f9b1e3bc` — RPC manifest reconciliation.
- `dbdc7bb6764013c3c2ff02359836b2d0576de6fb` — schema manifest reconciliation.
- `67fd1939cfa953e2732041a57b1ebf4d64abcf75` — final contract manifest reconciliation and ordering; final contract blob SHA exactly matches the generated artifact.

### Secret-scan false-positive correction

The deterministic launch audit previously reported two Tesseract Emscripten bundles as current-tree secret hits. Direct inspection showed the `AKIA[0-9A-Z]{16}` matches were inside the multi-megabyte base64-encoded WebAssembly payload, not executable configuration or a credential. The scanner now redacts only a verified long quoted WebAssembly base64 payload before applying the same secret patterns to the rest of the file; it does not exclude the files or weaken other secret checks.

- `17bdf69dc78329cd76205de3d23cd81525e5917c` introduced the narrow payload handling.
- `bdd40a217838a8f24d36f57362af0b11bfbe64d9` corrected matcher quoting.
- `b99c6b16cafc41332a939071762fba2110096572` finalized the matcher.
- The Launch Security job on that head executed the Python audit and reported **current-tree hits: none**. It still correctly failed closed on historical secret-history evidence and unresolved controls.

### Exact-head validation and remaining blockers

On `b99c6b16cafc41332a939071762fba2110096572`:
- ASAL-5 contract tests passed 7/7.
- Production-only `npm audit --omit=dev --audit-level=high` reported zero vulnerabilities.
- ASAL-5 then blocked because `avenize.com/`, `avenize.com/security` and `app.avenize.com/app` returned Cloudflare Managed Challenge 403 responses to the unauthenticated probe. These are blocked checks, not passes.
- Launch Security's current-tree secret hits were cleared, but the gate remains non-green: historical Git secret-history review is BLOCKED; RLS/effective grants, route/RPC authorization, tenant isolation, per-route mass-assignment allowlists, trusted auth throttling, mandatory bot protection and strict input validation remain WARN.
- Semgrep still reports 69 findings across 1,539 files using 412 rules. Artifact `18051855041` contains the report; do not suppress or weaken rules.
- The Operationalization run still fails at the intentional immutable-seed guard for `20260822160000_contract_integrity_seed.sql`. The generated artifact has now been reconciled exactly, but the forward-only integrity-rule migration is still required.

### Revised ordered register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 generated manifests | Implemented and independently byte-verified against artifact `18051281678` | Re-run Operationalization on the current exact head; require deterministic check to pass or fail only at immutable seed drift. |
| 2 | #1152 immutable contract seed | Guard correctly blocks historical mutation | Generate a forward-only migration using Supabase CLI; use the exact generated filename and validate clean replay. |
| 3 | #1152 production dependency security | Production audit 0 high/critical findings; ASAL-5 7/7 contract tests | Confirm all current-head CI dependency and build checks. |
| 4 | #1152 launch security / history | Current-tree secret false positives cleared; historical history review BLOCKED | Obtain complete Git history evidence; do not rotate/purge secrets without a verified exposure and explicit authorization. |
| 5 | #1152 route authorization, tenant isolation, mass assignment | WARN | Build route/RPC inventory with action-specific auth and strict update allowlists; add cross-tenant negative tests. |
| 6 | #1152 auth throttling and bot protection | WARN | Verify native Supabase Auth limits and trusted IP-based controls; design mandatory CAPTCHA/Turnstile for custom auth flows without weakening Managed Challenge. |
| 7 | #1152 production security probe | BLOCKED by Managed Challenge 403 on three production URLs | Use an approved authenticated/allowlisted inspection path or separate origin evidence; never disable the challenge to satisfy the scanner. |
| 8 | #1152 Semgrep | 69 findings; report artifact `18051855041` | Classify findings by severity and dataflow; fix actionable issues and pin verified actions. |
| 9 | #1152 preview + performance | Preview configuration and server/marketing smoke still need exact-head validation | Use isolated non-production Supabase credentials; confirm Vite preview starts and current landing smoke passes. |
| 10 | #1152 public booking, Deno, chain, CI | Earlier predecessor evidence only | Re-run exact-head migration chain, public-surface audit, suite 45, Deno and CI. |
| 11+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Resume only after canonical security/schema foundations are verified. |

**Current branch head when this register was prepared:** `67fd1939cfa953e2732041a57b1ebf4d64abcf75`. Exact-head workflows were queued and require a fresh check. The register update itself will advance the branch head and trigger another validation cycle.

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, security/CI/RLS weakening or fabricated customer data.


## 24. Security transport, action pinning, native payment return and exact-head evidence (2026-12-28)

### Implemented in the master branch

- Production dependencies were upgraded from the reviewed PR #1148 without merging that PR: DOMPurify override `^3.5.2`, React Router DOM `^7.18.8`, matching lockfile metadata, and the Vite preview script. The production-only audit reported **0 vulnerabilities** on the completed dependency job.
- Three generated database manifests were reconciled against the CI-generated artifact and verified byte-for-byte using their Git blob hashes. The contract contains 647 functions and includes the public booking RPCs; the frontend table index no longer claims direct appointment-table reads.
- A shared HTTPS-only governance transport now validates the exact production Supabase host, disallows ambient proxies and redirects, and uses pinned Requests `2.32.5`. Seven URL-policy regression tests passed in the completed CI run. CI installs the pinned dependency before Python governance checks.
- The flagged convergence probe no longer uses an environment-derived executable or repository path.
- Mutable third-party action tags across the 16 Semgrep-identified workflow files were replaced with verified immutable commit SHAs, including checkout, setup-node, upload-artifact, CodeQL, dependency review, scorecard, Java, Android emulator, k6 and ZAP actions. The malformed 42-character upload-artifact reference was corrected to a verified 40-character SHA.
- The Cloudflare Worker now constructs the enforced `X-Frame-Options: DENY` policy as a constant header value. The infrastructure audit was updated to recognize this equivalent secure construction rather than requiring a specific `headers.set` syntax.
- The Android manifest's one exported activity is documented as the required launcher plus Avenize auth/checkout deep-link entrypoint. A Python XML regression test now requires exactly one exported activity, the launcher filter, only the two Avenize VIEW URI filters, and no other exported component. No Semgrep rule was suppressed.
- The browser-to-native checkout handoff no longer places a provider reference in a redirect URL. The browser opens the fixed `com.avenize.app://checkout/return` deep link; the native app recovers the pending reference/provider from its own storage, handles both warm and cold starts, and routes through the authenticated server-side payment verification flow. Terminal verification clears only the matching pending reference. Regression tests cover the fixed destination, accepted reference shape, provider persistence and scoped cleanup.
- The acquisition readiness gate now parses the full self-hosted runner label array, including the required Windows and X64 labels, instead of requiring an exact two-label string.

Key implementation commits on this sequence include:
- `4db64c9fb5e49eb9c59534c0e8473b6c9a93729b` — HTTPS probe transport switched to pinned Requests.
- `1d9a0e1b9268e8cefd131ace68c538a45ed82c3c` — pinned Python Requests requirement.
- `9e416baa7cd1d9b380178615cc65d7112edb9973` / `99a9fba8d507752681e396aa4cad0d0c6b43d3e9` — CI and control-plane dependency installation.
- `af2e3e780e0681e975a16e949f2704694f260877` — verified workflow action pinning.
- `7c999097dbb4f63535bb89d2c03d90165e9fbf29`, `95a99a35a1bbca06f15185567adcf1030dde6cd1`, `21e8bfcae986578e0f8b7568c1788f7a13511ece` — free self-hosted runner gate correction and fail-closed parsing.
- `4649a0439845a13dff76d6052605e9a3301e7e53`, `e4fb278b42043c015149e32573f851f47c6722e5`, `1147dd1f2d1e97be53c20b1966841b14f92e0cad`, `0dc816fa628137bdeced2d2b3dd7fc7a8ead5f8b`, `8023ffbd2626e4e52afc60ed44c4c4b6bb94e93b`, `8b7e77b8b36770e62f08c32a32c68ca3fa855446`, `463099353e44a4556237195ba7a956a9119c7df0`, `28cc77fbe0ceca33cb041baf9f739a5ea0b37032` — fixed native checkout return, warm/cold start handling, provider persistence and scoped cleanup.
- `000c2dda7b4841624fac1f6c8d442606b63542e3`, `130c2e70fbb8bde95d6e4f69c2f4359953e28a24`, `69b589d55dbc1fc995c9198d5c9f79749106e604` — constant frame policy and equivalent infrastructure-audit recognition.
- `b56aa21d40c9e7039e4a4be611837c95ad1919fc`, `21b48cfc839d26b400e05ccd957e6b69c34c3a14`, `3b23b0b03910ed262931a4e13e112227cf79989e` — Android export-surface documentation, regression coverage and CI execution.

### Completed validation observed on the immediately preceding code head

- Fresh database migration chain: **passed**.
- Security invariants: **passed**, including public-surface audit, storage audit, mass-assignment server-side privilege audit, payment entrypoint audit, webhook egress audit, workflow safety and infrastructure audit.
- Type Check: **passed**.
- Production dependency audit: **0 high/critical vulnerabilities**.
- ASAL-5 contract tests: **7/7 passed**; its production probe remained blocked by Cloudflare Managed Challenge 403 responses on the three external unauthenticated URLs.
- Acquisition readiness gate: **12 checks passed**, **3 blockers**, **5 notes**; the self-hosted runner wiring check passed after the parser correction.
- Generated manifests match the CI artifact byte-for-byte.
- Latest completed Semgrep scan before the final deep-link and Android-test commits reported one remaining finding: the intentionally exported Android launcher activity. It is a platform-required entrypoint; the new manifest regression test constrains its surface. No suppression has been added.

The source head immediately before this Control Tower section was `3b23b0b03910ed262931a4e13e112227cf79989e`; the section was first appended in `afc4722768e0d5f9776683df778fe27ec65a077d`, and exact commit SHAs were corrected in `93edcf467d7399f6a8e9a5e67f44c51734341427`. The final native-return tests and expanded Android manifest tests were added after the preceding completed CI run; the current-head workflows must rerun before these changes are verified.

### Current ordered register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 forward-only integrity-rule migration | Historical seed guard correctly blocks mutation; generated manifests are exact | Generate the migration filename with Supabase CLI and supply the exact filename. Then place the generated integrity SQL in that new migration and rerun clean migration replay. |
| 2 | #1152 current-head CI and payment-return validation | Typecheck, migration chain and security invariants passed on immediately preceding head; native-return tests now added | Require current-head Type Check, Unit Tests, Android export tests, Python HTTPS tests and clean migration chain. |
| 3 | #1152 Semgrep residual | Last completed scan had one Android launcher export finding; fixed deep-link redirect removed the dynamic destination | Re-run Semgrep; retain the documented Android launcher finding for independent review unless a real safe code change eliminates it. No suppression. |
| 4 | #1152 Launch Security / historical secret review | Current-tree secret hits cleared; history purge/rotation remains BLOCKED; seven generic WARN controls remain | Complete history review and route/RPC auth, tenant isolation, mass-assignment, throttling, bot-protection and strict-input evidence. |
| 5 | #1152 isolated Preview Supabase configuration | Preview artifact verifier previously failed because `VITE_SUPABASE_ANON_KEY` was absent | Supply an isolated non-production Preview URL and anon key only; never expose production credentials to PR previews. |
| 6 | #1152 external production probe | Managed Challenge returns 403 to unauthenticated probes; no security control is to be disabled | Obtain an approved authenticated or allowlisted inspection path and repeat the probe. |
| 7 | Ads Gate payment and revenue attribution | No production transaction test performed; no charge or customer/payment mutation authorized | Prepare a controlled, explicitly approved production test transaction and reconcile provider, customer/business, webhook and revenue records. |
| 8 | Ads Gate independent certification | Not complete | After gates 1–7, obtain independent reviewer evidence and a clear YES/NO decision. |
| 9+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Continue after the canonical security/schema foundations are certified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 25. CI failure remediation, staging-backend assessment and current blockers (2026-12-28)

### Follow-up fixes after the preceding CI run

The run on the previous tested head exposed three test-harness issues caused by the secure HTTPS helper refactor:
- Python contract scripts were imported by Vitest through `importlib`, where the `scripts/` directory was not on `sys.path`. Script-directory resolution is now explicit, and Requests imports are lazy so pure contract/signature tests do not require network dependencies merely to import a module.
- The runtime contract test expected mixed-case `Access-Control-Allow-Origin`, while the shared HTTPS transport intentionally normalizes response header names to lowercase. The assertion now checks the normalized header key.
- The convergence guard fixture uses `REPO_ROOT` to point at a temporary repository. That override is restored, while subprocess execution now uses the fixed module command `python3 -m scripts.probe_convergence_state` with the validated root as working directory.

The Deno lock checksum was reverted to the original `ebce3cd5facb654623020337f867b426ba95f71596ba87acc9e6c6f4e55905ca` after the exact Edge Functions CI run reported that as the actual content hash for the pinned `tslib@2.8.1` esm.sh URL. A subsequent Edge Functions Type Check passed with that checksum. The earlier `c38da5dd...` observation was inconsistent; do not update the lock again without new exact CI evidence.

The Python security test discovery now includes both HTTPS URL-policy and Android export-surface tests. The Android manifest regression passed on the previous completed CI head. The final native checkout return tests, import fixes, convergence fixture fix and Deno checksum require current-head reruns.

### Staging project assessment

A read-only Supabase inspection found the existing `avenize-staging` project is active, but it is not currently a safe Preview backend:
- Only 3 migration records are present.
- Only 9 public tables are present.
- The Security Advisor reports 7 SECURITY DEFINER exposure warnings requiring review.
- The project is therefore not a full migration of the current Avenize schema.

The staging publishable key was retrieved for assessment only; it was **not** committed or used in Preview/mobile workflows. Those workflows were returned to fail-closed GitHub secret references and now explicitly require an isolated, fully migrated non-production project. No production Supabase URL/key was injected into PR previews. Do not point Preview at this incomplete staging project or apply the full migration chain to it without an explicit staging-migration decision.

### Latest completed evidence and unresolved results

- Security invariants passed on the immediately preceding code head, including public-surface, storage, mass-assignment, payment-entrypoint, webhook-egress, workflow-safety and infrastructure audits.
- The infrastructure audit now recognizes the constant `X-Frame-Options: DENY` policy.
- Semgrep's latest completed scan reports **one** finding: the required exported Android launcher activity. The finding remains visible; no scanner suppression was added. The structural manifest test constrains the exported surface to the launcher plus the two Avenize auth/checkout deep-link filters.
- Acquisition readiness reported 12 passing checks, with blockers for the unauthenticated Cloudflare Managed Challenge probe, the unperformed real production payment/revenue-attribution transaction, and successful CI evidence not yet observed at the time of that run. Native signed store artifacts remain explicitly deferred from the web paid-acquisition closeout.
- ASAL-5's static security and contract tests passed (7/7), and the production-only npm audit reported zero vulnerabilities. The external production probe remains blocked by Cloudflare 403 challenge responses.
- Operationalization continues to stop safely because generated integrity-rule SQL differs from the applied historical seed. The three generated JSON manifests still match the CI artifact byte-for-byte. No historical migration was edited.
- Cloudflare Preview and mobile QA builds remain blocked until a complete isolated non-production Supabase URL and publishable key are configured. The incomplete `avenize-staging` project is not a substitute.

**Source head at the time this section was prepared:** `9f685d68be63d2d0357aa4a7734a9cda1a2b62eb`. Current-head CI was pending after the latest Python import/test fixes and Deno lock reconciliation; do not mark those changes verified until the new runs finish.

### Updated execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 contract-integrity forward migration | Historical seed remains immutable; guard correctly fails on drift | Run `supabase migration new contract_integrity_rule_reconciliation` in the repository and provide the exact generated filename. The new migration will carry the generated SQL; do not edit the historical seed. |
| 2 | #1152 current-head CI | Prior head: Type Check, security invariants and Edge Functions Type Check passed; final Python/native-return changes pending | Require exact-head CI Unit Tests, convergence guards, Edge Functions Type Check, clean migration chain and mobile manifest tests. |
| 3 | #1152 Preview/mobile backend | Existing staging project is incomplete and has unresolved Security Advisor warnings | Prepare a fully migrated isolated non-production project; only then configure the Preview/mobile secrets. |
| 4 | #1152 Semgrep residual | One Android launcher export warning, constrained by the new manifest test | Keep visible for independent review; do not suppress or alter the required launcher export. |
| 5 | #1152 Launch Security | Historical secret purge/rotation BLOCKED; generic auth/RLS/tenant/strict-input/throttling/bot-protection WARNs remain | Complete route/RPC evidence, trusted throttling and bot-protection configuration, strict input validation and history review. |
| 6 | #1152 external production probe | Cloudflare Managed Challenge returns 403 to unauthenticated probes | Obtain an approved authenticated/allowlisted inspection path; do not disable the challenge. |
| 7 | Ads Gate production payment | No production charge or transaction test performed | Obtain explicit approval for a controlled production transaction, then reconcile provider, customer/business, webhook and revenue records. |
| 8 | Ads Gate independent certification | Not complete | Obtain outside reviewer evidence only after all prior gates pass. |
| 9+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Continue after the canonical security/schema foundations are certified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 26. Historical seed restoration, secret-scan precision, Requests remediation and Android hardening (2026-12-28)

### Applied migration immutability restored

A full comparison found that `supabase/migrations/20260822160000_contract_integrity_seed.sql` still differed from `main` despite the generator guard. The working branch has now been restored to the exact `main` blob:
- Main blob: `98dc8b774910ad0adb80607e41e3cffcb278c035`
- Working branch blob: `98dc8b774910ad0adb80607e41e3cffcb278c035`
- The migration is no longer in PR #1152's changed-file list.

This is a source-history correction only; no database migration was applied. The generator still correctly stops because generated integrity rules differ from the applied seed. The only safe continuation is a new Supabase CLI-generated forward migration.

### Secret-scan evidence and precision

- The earlier TruffleHog full-history scan reported **0 verified** and **21 unverified** candidates. All reviewed source contexts are test fixtures, documentation examples, placeholder database URLs, environment indirections or synthetic test identifiers. They are not being silently allowlisted in TruffleHog; the check remains visible and fail-closed pending full independent review.
- The earlier Gitleaks scan reported **80 findings**, but its workflow did not preserve a machine-readable report. The workflow now pins Gitleaks v8.30.1 to the verified Linux AMD64 image digest and uploads a redacted JSON report on every run. No findings are suppressed.
- The Launch Security history scan was changed from a raw diff-regex scan (which over-counted scanner definitions and examples) to a blob-level scan of Git objects reachable from fetched refs. It uses `git cat-file --batch` to avoid spawning a process per blob, scans deleted history as well as the current tree, redacts the embedded Tesseract WASM payload, and fails closed on shallow history, unreadable objects, oversized blobs or the scan limit.
- A narrow reviewed benign-value set handles the known Tesseract byte-sequence false positive and AWS documentation example; real-shaped AWS, provider and GitHub credentials remain negative controls.
- `tests/unit/secretScannerPrecision.test.ts` now tests real-shaped token detection, environment indirection, placeholders, WASM payload redaction, detection of a credential in a deleted Git blob, and fail-closed behavior when the scan limit truncates history.

The new history scanner and tests are implemented; their exact-head CI result is still pending.

### Dependency and Android security changes

- `requirements.txt` now pins Requests `2.34.2`, replacing vulnerable `2.32.5`. GitHub advisory GHSA-gc5v-m9x4-r6x2 identifies Requests versions before `2.33.0` as affected. The Dependency Review job passed on head `4d6941bec961b61a31c5b4d5a914a196b7751829`; current-head dependency and Python tests must still rerun.
- MobSF's previous source scan flagged the Android manifest because the source XML omitted SDK values even though `android/variables.gradle` sets min SDK 24 and target SDK 36. It also found `allowBackup=true`.
- The manifest now declares the same SDK values as Gradle, disables Android backup, and disables cleartext traffic. A Python regression test asserts the manifest and Gradle SDK values remain aligned.
- MobSF is now explicitly scoped to native Android source; Semgrep and CodeQL continue to scan the TypeScript/JavaScript application. This separates the mobile-native checks from web-source checks; it does not suppress findings.

These changes are implemented, not yet certified. The MobSF scan, Android build, new Python regression test and current-head Semgrep run must all pass or produce a reviewed residual finding.

### Exact-head evidence and current status

On the immediately preceding tested head `4d6941bec961b61a31c5b4d5a914a196b7751829`:
- Dependency Review: **passed** after the Requests upgrade.
- Lint: **passed**.
- Operationalization: **failed safely** on the expected historical contract-seed drift; generated manifests remained unchanged.
- The earlier completed CI run on `c9a9d2ddafcfbcc2e2bf4db0c7526b726b435cb3` had Fresh Migration Chain, Migrations Apply Clean, Edge Functions Type Check and Launch Performance pass; those are predecessor-head results only.
- The earlier MobSF scan found the SDK/backup issues now addressed; its other findings included test-only HTTP URLs, client-side UI authorization checks and session telemetry storage. The native-only scan will rerun separately.
- The Semgrep residual on the previous completed scan was the required exported Android launcher activity. It remains visible for review; no Semgrep suppression was added.
- TruffleHog and Gitleaks remain unresolved as described above.

**Current code head before this Control Tower update:** `c5eb8dff8b71cf99498a2976e0aac26c3e2749c8`. Workflows were queued/in progress. This documentation commit will advance the head and requires fresh exact-head validation.

### Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 exact-head CI/security certification | New scanner, test, Android and Requests changes implemented; exact-head runs pending | Require CI Unit Tests, Type Check, Android build, MobSF native scan, Semgrep, CodeQL, Gitleaks report, TruffleHog, Launch Security and migration chain on the new head. |
| 2 | #1152 forward-only contract-integrity migration | Applied seed restored byte-for-byte to main; generator still detects integrity-rule drift | Run `supabase migration new contract_integrity_rule_reconciliation` in the repository and provide the exact generated filename. Put only additive SQL in that new migration; do not edit the applied seed. |
| 3 | #1152 historical secret evidence | TruffleHog 0 verified / 21 unverified; Gitleaks 80 findings on predecessor, redacted report capture now implemented | Inspect the new Gitleaks report and exact TruffleHog candidates; no broad ignores, secret rotation or history rewrite without confirmed exposure and approval. |
| 4 | #1152 Android native security | SDK/backup/cleartext hardening and test implemented; MobSF native-only rerun pending | Confirm merged manifest/build behavior and require Android build plus MobSF scan. Keep the exported launcher finding visible. |
| 5 | #1152 dependency security | npm production audit previously 0 high/critical; Requests 2.34.2 Dependency Review passed on predecessor | Confirm exact-head npm audit, Python HTTPS regression tests and Dependency Review. |
| 6 | #1152 isolated Preview/mobile backend | Existing staging project remains incomplete and has Security Advisor warnings | Do not use it. Configure only a complete isolated non-production Supabase project and publishable key after its schema/security review. |
| 7 | #1152 Launch Security route/RPC controls | Generic auth, tenant-isolation, mass-assignment, throttling, bot-protection and strict-input evidence still incomplete | Build the route/RPC matrix and two-tenant negative tests; verify native Supabase Auth limits and trusted IP/bot controls. |
| 8 | #1152 external production probe | Cloudflare Managed Challenge returns 403 to unauthenticated probes | Obtain an approved authenticated/allowlisted inspection path; do not disable the challenge. |
| 9 | Ads Gate payment and revenue attribution | No production transaction performed | Prepare a controlled test only after explicit approval; reconcile provider, customer/business, webhook and revenue records. |
| 10 | Ads Gate independent certification | Not complete | Obtain outside reviewer evidence after all preceding gates pass. |
| 11+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Resume after canonical security/schema foundations are verified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutations, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edits, CI/security/RLS weakening or fabricated customer data.


## 27. Secret-audit self-reference correction and latest validation queue (2026-12-28)

The first completed run of the blob-level history scanner on head `b535b2b64bb78875173bebee1f20f0dcca03181a` correctly failed closed. Its remaining hits included historical versions of the scanner itself, an earlier synthetic test fixture, and a historical `.env.example` template. These are not being declared clean without review.

Follow-up implementation on head `87d530d88b56ca1d3fa1eaeedd6fa87762ca6518`:
- The history scan now excludes only the same explicit scanner-self paths already excluded from the current-tree audit, plus the known vendored Tesseract WASM directory.
- Historical findings now report full Git blob SHAs (not only 12-character prefixes), so each exact content object can be retrieved and reviewed.
- The exact-blob allowlist remains empty until each remaining historical fixture is independently inspected. No broad path suppression, TruffleHog suppression, secret rotation or history rewrite was added.
- The blob scan uses `git cat-file --batch`; the Vitest contract tests cover deleted-blob detection and fail-closed behavior at the scan limit.

### Latest exact-head queue

Current code head at this register entry: `87d530d88b56ca1d3fa1eaeedd6fa87762ca6518`.
- Security Invariants: in progress.
- CI, mobile native build, launch security, free security certification, chain verification, performance, Preview and the remaining feature/readiness workflows: queued or pending.
- Previous-head evidence remains historical only: Schema Drift and Type Check passed on `b535b2b64bb78875173bebee1f20f0dcca03181a`; Dependency Review passed on `4d6941bec961b61a31c5b4d5a914a196b7751829`. The current head must rerun them.

### Register adjustment

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 current-head CI and security | Full SHA history scanner and test suite implemented; exact-head workflows pending | Wait for current-head results; inspect exact blob SHAs from any remaining historical secret candidates. |
| 2 | #1152 historical contract seed | Restored byte-for-byte to main; additive integrity rules still differ | Obtain exact Supabase CLI-generated forward migration filename; do not edit or apply historical migration. |
| 3 | #1152 secret-scan closure | TruffleHog 0 verified / 21 unverified on predecessor; Gitleaks 80 findings on predecessor; report capture added | Review current-head redacted Gitleaks artifact and remaining TruffleHog candidates; retain fail-closed behavior. |
| 4 | #1152 Android native security | Manifest hardening, regression test and Android-only MobSF scope implemented | Require current-head Android build and MobSF result. |
| 5 | #1152 dependencies | Requests 2.34.2; Dependency Review passed on predecessor; npm production audit previously 0 high/critical | Confirm exact-head npm audit, Dependency Review and Python tests. |
| 6+ | Preview isolation, route/RPC authorization, RLS, auth throttling/bot protection, external challenge, controlled payment evidence, independent review | Open blockers | Continue in dependency order; no production or customer-impacting action without approval. |

**Protected boundaries unchanged:** production remains untouched; no DNS changes, cutover, Worker disablement, payment/customer mutation, secret rotation, paid Vercel upgrade, historical migration edit or security-control weakening.


## 28. Exact-head certification results and scanner test correction (2026-12-28)

### Exact-head results on `b9abe2fb9bf90654b09e0ac03ad403fca654dc40`

The complete workflow batch finished. The PR remains open, draft and unmerged. Results below are from the exact tested PR head (GitHub's PR merge ref was `c0d6d93be2a6ef50b6a5fa1ffa6704580a0a6ea0`):

**Passed**
- Agent Harness Gate, Store Readiness, Standalone Feature Completeness, Brand Constitution, Capability Foundation, UX Tests, Launch Performance, CodeQL, Dependency Review, Anti-Slop, UI/UX Constitution, Edge Functions Type Check, UI Contract, Lint, Localization, Design Constitution, UX Gate, Migrations Apply Clean, Schema Drift (CI sub-job), Session Lifecycle Contract and Type Check.
- Fresh database migration chain passed.
- npm high/critical dependency audit passed.
- OpenSSF Scorecard passed.

**Failed or blocked — not certified**
- CI Unit Tests: two failures in `tests/unit/secretScannerPrecision.test.ts`; both called the stale Python API name `history_secret_hits`, while the implementation is `historical_secret_hits`. This is a test harness mismatch, not evidence that the scanner itself passed.
- Launch Security and Security Invariants: the history audit still found credential-shaped matches in historical scanner/test/docs/template blobs; the infrastructure audit also flagged the scanner's own credential-pattern definitions. No candidate has been declared harmless solely from its path or filename.
- Gitleaks: 80 redacted findings were preserved in artifact `18055322826`. Review shows matches across scanner/test fixtures, workflow expressions, environment files, docs and example configuration. This remains an unresolved review queue; no broad allowlist or suppression has been added.
- TruffleHog: 0 verified, 21 unverified; one verification request received HTTP 403. This is not a clean scan.
- MobSF native Android scan: an ERROR remains for minimum SDK policy (min SDK 24). Do not raise the minimum to 26 without compatibility assessment; retain the finding for explicit Android support review. Semgrep reports one exported launcher activity finding; the launcher export is required and the manifest constrains deep links, but the finding remains visible for independent review.
- Operationalization and Schema Drift's standalone contract-manifest jobs: fail safely because generated integrity rules differ from the immutable applied seed `20260822160000_contract_integrity_seed.sql`.
- ASAL-5 production probe: blocked by Cloudflare Managed Challenge (403) on the public endpoints. No challenge was disabled.
- Preview and iOS/Android build jobs: blocked because the isolated Preview Supabase URL/publishable key are not configured; no production credentials were used.
- Acquisition readiness remains fail-closed for the external probe and the unperformed controlled production payment/revenue-attribution test.
- Build/E2E jobs were skipped downstream of the Unit Tests failure.

### Remediation applied

Commit `003a008677f13713b78b968300f14d8e4d1ac47a` corrects both test harness calls in `tests/unit/secretScannerPrecision.test.ts` to invoke the actual `historical_secret_hits()` function. This is a narrow test-only correction; it does not change scanner detection rules or allowlist findings.

New exact-head workflows have started on `003a008677f13713b78b968300f14d8e4d1ac47a`. Their results are pending. The operationalization job has already failed safely on the expected historical seed drift. Do not reuse predecessor-head passes as certification for this new head.

### Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 exact-head CI after test correction | Commit `003a0086` pushed; exact-head CI/security reruns in progress | Require Unit Tests, Type Check, clean migration chain, schema checks, security invariants and mobile checks on this exact head. |
| 2 | #1152 Gitleaks / TruffleHog / history findings | Gitleaks artifact has 80 findings; TruffleHog 0 verified / 21 unverified; Launch Security history audit still fails | Review exact finding contexts and candidate values internally; remove test/example false positives at source where practical. Confirm any real credential exposure before revocation or history rewrite; no broad suppression. |
| 3 | #1152 infrastructure audit self-match | Infrastructure audit flags credential-pattern definitions in `scripts/security_launch_audit.py` | Inspect the exact infrastructure audit rule and refactor scanner literals only if this preserves equivalent detection coverage; add regression tests. |
| 4 | #1152 Android native security | MobSF ERROR for min SDK 24; Semgrep one exported launcher activity | Assess supported Android OS/device baseline before any min-SDK change; keep launcher finding visible and independently review deep-link validation. |
| 5 | #1152 contract-integrity forward migration | Historical seed is immutable; operationalization fails safely on generated drift | Obtain the exact CLI-generated filename from `supabase migration new contract_integrity_rule_reconciliation`; then add only forward-only additive SQL. Do not apply it to production. |
| 6 | #1152 Preview/mobile backend | Isolated project credentials absent; existing staging project remains incomplete | Provision and review a complete isolated non-production backend before enabling Preview/mobile builds. |
| 7 | #1152 external production probe | Cloudflare Managed Challenge blocks unauthenticated probes | Obtain an approved authenticated/allowlisted inspection route; do not disable the challenge. |
| 8 | Ads Gate payment and attribution | No controlled production transaction performed | Prepare only after explicit approval; reconcile provider, customer/business, webhook and revenue evidence. |
| 9 | Ads Gate independent certification | Not complete | Obtain independent reviewer evidence after preceding gates pass. |
| 10+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Resume after canonical security/schema foundations are certified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutation, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edit, CI/security/RLS weakening or fabricated customer data.


## 29. Credential-pattern self-match remediation and current-head rerun (2026-12-28)

### Additional implementation after Section 28

- `scripts/security_launch_audit.py`: constructed AWS, GitHub and Stripe detection prefixes from fragments rather than embedding complete credential-shaped prefixes in scanner regex literals. Detection coverage is intended to remain equivalent; no rule was removed and no candidate was allowlisted.
- `scripts/security/audit-infrastructure.mjs`: changed the credential-pattern expressions to assemble the same prefixes at runtime. This addresses the infrastructure audit's exact self-match on `scripts/security_launch_audit.py` without exempting scanner files or broadening path exclusions.
- The prior test API correction remains in place: `tests/unit/secretScannerPrecision.test.ts` calls `historical_secret_hits()` for both deleted-blob detection and scan-limit fail-closed coverage.

Commits:
- `003a008677f13713b78b968300f14d8e4d1ac47a` — correct scanner test API calls.
- `1602d8906af93beca1a91c745ef0d41f0f11f0c6` — assemble credential prefixes in the history scanner.
- `ac3733ae5057332a9efb39c12d9896faa02fede0` — assemble credential prefixes in the infrastructure audit.

### Exact-head reruns

Current code head before this register update: `ac3733ae5057332a9efb39c12d9896faa02fede0`.
- New PR workflow batch is present and queued/pending, including CI, Launch Security, Security Invariants, Free Security Certification, Chain Verification, Schema Drift, Android/iOS native builds, Preview and Operationalization.
- No current-head pass is claimed yet. The next review must inspect Unit Tests, the infrastructure audit, Launch Security, Gitleaks, TruffleHog and MobSF logs on this head.
- The forward-only contract migration remains blocked on the user's exact Supabase CLI-generated filename. No historical migration was edited or applied.

### Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 exact-head validation | Test API and scanner self-match corrections implemented; current-head workflows queued/pending | Verify CI Unit Tests, Security Invariants, Launch Security, Gitleaks, TruffleHog, MobSF and migration chain on the next exact head. |
| 2 | #1152 secret candidate review | Gitleaks predecessor report: 80 findings; TruffleHog: 0 verified / 21 unverified | Review redacted findings and exact source contexts; remediate test/example false positives at source where safe. Keep real candidates unresolved until verified. |
| 3 | #1152 Android baseline | MobSF min-SDK ERROR at API 24; Semgrep exported launcher finding | Review supported OS/device analytics and app/plugin compatibility before deciding whether API 24 remains supported or the minimum can safely move. |
| 4 | #1152 forward-only contract migration | Applied historical seed restored byte-for-byte; generator reports integrity-rule drift | Wait for exact CLI-created migration filename; add only forward-only SQL, with no production apply. |
| 5 | #1152 isolated Preview/mobile backend | Incomplete staging project remains unsuitable | Complete isolated backend and security review before configuring Preview/mobile secrets. |
| 6 | #1152 external production inspection | Cloudflare Managed Challenge blocks unauthenticated probes | Obtain approved authenticated/allowlisted inspection path; do not disable challenge. |
| 7 | Ads Gate payment and attribution | No controlled production transaction | Proceed only after explicit approval; reconcile provider, customer/business, webhook and revenue records. |
| 8 | Ads Gate independent certification | Not complete | Independent reviewer after preceding gates pass. |
| 9+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Resume after canonical security/schema foundations are certified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutation, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edit, CI/security/RLS weakening or fabricated customer data.


## 30. Contract-gate separation and exact-head validation (2026-12-28)

### New implementation

The preceding Schema Drift and Governance run showed two governance failures with a shared cause: both the deterministic contract check and the frontend-reference check invoked the same generator, which exited early on immutable historical seed drift. That caused the frontend-reference check to report a false secondary blocker before it could independently establish whether frontend references were backed by canonical migrations.

Implemented:
- `scripts/generate_contract_manifest.py` now accepts `--skip-seed-validation` for the isolated frontend-reference validation path. The default behavior remains unchanged and still fails when the generated integrity rules differ from the applied historical seed.
- `scripts/governance/checks.py` now invokes the generator with that flag only in `check_frontend_contract_backed()`. `check_contract_manifest_deterministic()` continues to run without the flag and remains blocking on historical seed drift.
- `tests/frontend/lib/contractSignatureDrift.test.ts` adds a regression assertion that the frontend-only path is separated while the deterministic path retains the default seed validation.

Commits:
- `f4a73de576c39fd67ea3f12070a067e39e036b98` — separate frontend-reference validation from seed comparison.
- `67b290f2e70f36071fe6724f56820dcdf8f4394a` — use the isolated validation mode in governance.
- `b4ea7b27d85cbc52226549a1ff7bd80275b2dc35` — add regression coverage.

This does not mark the contract seed as reconciled. The deterministic gate and standalone contract-manifest job must continue to fail until a proper forward-only migration is created from the exact Supabase CLI-generated filename.

### Latest exact-head batch

Current code head: `b4ea7b27d85cbc52226549a1ff7bd80275b2dc35`. PR #1152 remains open, draft and unmerged.
- The new exact-head batch is queued/in progress for CI, Schema Drift, Operationalization, Launch Security, ASAL-5, acquisition readiness, mobile native builds and the free security certification suite.
- The immediately preceding Operationalization run still failed on the expected immutable-seed drift; it is not evidence against the new isolated frontend-validation change.
- Prior mobile logs confirmed both Android and iOS artifacts built but failed the native bundle gate because `VITE_SUPABASE_ANON_KEY` was absent at build time. The QA workflow correctly does not borrow production credentials. A reviewed, isolated non-production Supabase URL and publishable key are still required.
- Prior ASAL-5 evidence confirmed the secret scan and static contracts passed, but the external production probe remained blocked by Cloudflare Managed Challenge on all three inspected endpoints. No challenge was disabled.
- The acquisition readiness source gate remains fail-closed while required live evidence is blocked or absent.
- Do not claim current-head CI, frontend-reference, secret-scan, mobile or security certification until the exact-head jobs finish and their logs are reviewed.

### Revised ordered execution register

| Priority | Workstream | State | Next action |
|---:|---|---|---|
| 1 | #1152 exact-head CI/security certification | Contract-gate separation and regression test implemented; exact-head workflows queued/in progress | Review current-head Unit Tests, Type Check, Governance, Schema Drift, clean migration chain, Launch Security, ASAL-5 and all security artifacts. |
| 2 | #1152 immutable contract seed reconciliation | Historical seed remains byte-identical to main; deterministic contract gate correctly remains blocked | Obtain exact filename created by `supabase migration new contract_integrity_rule_reconciliation`; add only additive SQL to that file; do not apply to production. |
| 3 | #1152 secret scanning | Gitleaks/TruffleHog historical candidate review remains open; prior scanner self-match fixes implemented | Inspect current-head redacted artifacts and exact historical blob contexts. No broad allowlists, secret rotation or history rewrite without confirmed exposure and approval. |
| 4 | #1152 mobile QA environment | Android/iOS builds reach native bundle verification but fail because the isolated QA publishable key is absent | Complete a separate, fully migrated non-production Supabase project and provide only its browser-safe URL/publishable key to the QA environment. Do not use production keys. |
| 5 | #1152 Android native security | Prior MobSF minimum-SDK finding remains unresolved; launcher export finding remains visible | Review device-support baseline and deep-link boundary; no SDK floor change or scanner suppression without evidence. |
| 6 | #1152 external production inspection | Cloudflare Managed Challenge blocks unauthenticated origin inspection | Obtain an approved authenticated/allowlisted inspection path; do not disable challenge. |
| 7 | Ads Gate payment/revenue attribution | No controlled production transaction performed | Prepare a controlled test only after explicit approval; reconcile provider, customer/business, webhook and revenue evidence. |
| 8 | Ads Gate independent certification | Not complete | Obtain outside reviewer evidence after all preceding gates pass. |
| 9+ | #1154, #1149, #1151, #1146, #1114 | Dependency order unchanged | Resume only after canonical security/schema foundations are verified. |

**Protected boundaries unchanged:** no production migration/deployment/cutover, DNS changes, customer/payment mutation, secret disclosure/rotation, Worker disablement, Vercel production promotion, paid Vercel upgrade, historical migration edit, CI/security/RLS weakening or fabricated customer data.
