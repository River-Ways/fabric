# Avenize Project Baseline and Workstream Audit

**Audit date:** 2026-12-13  
**Repository:** `River-Ways/fabric`  
**Default branch:** `main`  
**Audited main SHA:** `ee853666ec98fde08273db0f83dad35f6829b227`  
**Audit branch:** `docs/project-baseline-audit-20261213`  
**Status:** Repository/workstream reconnaissance completed; runtime, production and data-plane certification remain open.

## 1. Executive decision

Avenize is not blocked primarily by a shortage of feature ideas. The immediate delivery risk is uncontrolled work-in-progress: many large open PRs, divergent candidate branches, stacked dependencies, repeated edits to the same source and migration files, generated contract drift, and incomplete CI/release evidence.

**Project decision:** pause new feature implementation while the current work is reconciled. Do not merge or close PRs solely from title, age, draft state or apparent overlap. First compare complete diffs, tests, migration effects, branch ancestry and production evidence.

No runtime code, database, secret, deployment configuration, production route, payment or feature flag was changed during this audit. This branch contains audit documentation only.

## 2. Scope and method

The audit used GitHub repository metadata and source-control evidence:
- Confirmed repository default branch and current main ref.
- Enumerated open pull requests through paginated GitHub REST results.
- Enumerated the first three pages of repository branches.
- Compared PR base/head refs and commit ancestry for key candidates.
- Compared changed-file lists to identify overlapping work.
- Inspected selected source patches, including onboarding and public booking security changes.
- Inspected selected CI run/job results and logs.
- Reviewed existing architecture and operational documentation already present in the repository.

This is a repository and workstream baseline, not a complete live production audit. It does not establish current deployed Worker SHA, live Cloudflare route targets, live Supabase schema/RLS state, production secrets, customer data state, or end-to-end customer readiness.

## 3. Repository baseline

| Item | Observed evidence | Assessment |
|---|---|---|
| Repository | `River-Ways/fabric` | Confirmed correct connected repository |
| Default branch | `main` | Confirmed |
| Main ref | `ee853666ec98fde08273db0f83dad35f6829b227` | Baseline recorded |
| Open PRs | 289 (100 + 100 + 89 across three API pages) | High work-in-progress volume |
| Draft PRs | 273 | Most work is not declared review-ready |
| Ready PRs | 16 | Small review-ready minority |
| PRs targeting a non-main branch | 74 | Dependency/stacking risk |
| PRs last updated more than 30 days before audit date | 119 | Stale-work triage required |
| Branch inventory | At least 300 names across first three listing pages | Branch cleanup and ownership mapping required |

PR title keyword searches show substantial activity around CI/release/gates, security/authorization, onboarding, CRM/customer experience, AI/automation, brand/design and HR/people. Those keyword counts overlap and are not a count of unique requirements or completed capabilities.

### Interpretation

- An open PR is not proof of an implemented or usable feature.
- A mergeable flag is not a security, migration or product-readiness certification.
- A draft flag is not proof that the work is abandoned.
- A stale PR may contain useful work, but must be revalidated against current main and current requirements.
- Non-main base branches mean the PR may depend on another unmerged PR. These must be treated as dependency chains, not independent merge candidates.

## 4. High-risk PR overlap and dependency findings

### 4.1 Customer One candidate conflict

| PR | Scope | Diff size | State |
|---|---|---:|---|
| [#870](https://github.com/River-Ways/fabric/pull/870) | Broad Customer One candidate: brand, onboarding, reliability and security | 225 files; +15,885 / -3,678 | Ready for review, not merged |
| [#909](https://github.com/River-Ways/fabric/pull/909) | Signup-to-first-win onboarding and transactional email closeout | 169 files; +8,424 / -1,166 | Draft, not merged |

Both target `main`, but their branch histories diverge. Comparing the candidate branch refs reports 495 commits ahead on #909 and 469 commits behind relative to #870's branch. Their changed-file lists overlap in **78 files**.

**Disposition:** do not merge #870 and #909 independently. Select one canonical Customer One integration base only after a complete file-level comparison, migration comparison, test review and dependency reconciliation. Preserve useful unique work from the other branch as explicitly reviewed changes, not as a blind merge.

### 4.2 Onboarding overlap

| PR | Scope | Changed files | Overlap with #909 |
|---|---|---:|---:|
| [#909](https://github.com/River-Ways/fabric/pull/909) | Customer One onboarding closeout | 169 | — |
| [#922](https://github.com/River-Ways/fabric/pull/922) | Onboarding resume, recovery and invitation journey | 50 | 27 |
| [#936](https://github.com/River-Ways/fabric/pull/936) | Verified membership before activation | 3 | 3 |
| [#939](https://github.com/River-Ways/fabric/pull/939) | Invitation confirmation and release-gate repairs | 120 | 67 |

#909, #922, #936 and #939 all touch important shared signup, invitation, callback or onboarding surfaces. #936 is a small, focused change, but its three files are also changed by #909 and #922.

**Disposition:** consolidate into one canonical onboarding/auth flow. Review the narrow membership-activation guard from #936 as a candidate invariant to preserve. Do not merge the overlapping onboarding PRs without resolving the source-of-truth implementation and tests.

### 4.3 Public booking security duplication

| PR | Base | Scope |
|---|---|---|
| [#939](https://github.com/River-Ways/fabric/pull/939) | main | Broad invitation/security/release-gate candidate; also modifies public booking |
| [#943](https://github.com/River-Ways/fabric/pull/943) | #939 branch | Dedicated public booking availability RPC security change |
| [#944](https://github.com/River-Ways/fabric/pull/944) | main | Quick-win hardening; includes public booking and other fixes |

#943 and #944 both add `supabase/migrations/20261211000000_public_booking_availability_rpc.sql`. The inspected migration patches are identical (122 lines). The two PRs overlap in 10 changed files. #943's branch is reported non-mergeable and is 21 commits ahead / 76 behind its base branch. #939 and #944 overlap in 39 files.

The public booking source changes in #939 and #944 are also materially overlapping. #943 changes the availability query to use the RPC.

**Disposition:** one canonical public-booking security implementation and one migration history only. Reconcile the final source, database contract, generated manifests, migration ordering and tests before any integration. Do not apply or replay either migration in production as part of this audit.

### 4.4 Stacked workstreams

| Workstream | Observed chain | Risk |
|---|---|---|
| Business Playbooks / HR lifecycle | #945 (main) → #946 (base #945 branch) → #947 (base #946 branch) | Child PRs cannot be treated as independent mainline changes |
| Human Business Layer / Business Wrapped | #920 (main) → #923 (base #920 branch) → #926 (base #923 branch) | Product and UX work is stacked; related fixes also target the intermediate branch |
| Customer One follow-on fixes | #870 branch → #918, #891, #888, #887 and #885 | Several fixes depend on the Customer One candidate branch |
| Public booking | #939 branch → #943 | Security RPC branch depends on a broad unmerged release-gate branch |
| Ads Gate product integration | #772 → #778 → #795 | Integrated release and product workflow chain |
| Design / workspace redesign | #676 / #696 / related redesign branches | Multiple alternative redesign bases remain open |

**Disposition:** create an explicit dependency graph for every non-main PR. Merge order must follow the dependency graph only after each parent candidate is certified. Superseded branches should be closed only after their unique changes have been preserved or explicitly rejected.

## 5. Other high-value PR inventory

These are relevant work items, not approved merge recommendations.

| PR | Area | Audit observation |
|---|---|---|
| #921 | Three-stage infrastructure roadmap | Documentation-only; useful input to master delivery plan |
| #948 | Three-stage build plan and B2B visibility architecture | Documentation-only; useful input; its latest checks are not all green |
| #944 | Quick-win hardening | Broad 54-file candidate; overlaps with #939 and #943 |
| #941 | Web app distribution/PWA | Separate distribution work; assess against current mobile strategy |
| #929 | Aven companion / trusted agent UI | Foundation work; review permissions, human approval and execution boundaries |
| #920/#923/#926 | Human Business Layer / Wrapped | Stacked product work; ensure claims remain evidence-backed |
| #945/#946/#947 | Playbooks / People lifecycle / governance | Stacked domain work |
| #886 | Files and document intelligence | Review against the unified documents, spreadsheets, presentations and file-management product scope |
| #865 | Ads Gate evidence-driven blockers | Reconcile with current Ads Readiness gate and production evidence |
| #859 | Support Command Centre | Review against actual support operations and tenant boundaries |
| #857 | Business Workforce hub | Review against People/HR workstream and existing People module |
| #725/#724/#720/#585 | Finance, payroll and settlement | Multiple historical finance/security candidates; reconcile against current ledger and Paystack contracts |
| #692 and older security PRs | Catalog-wide authorization and security | Revalidate against current migration state and runtime evidence |

## 6. CI, generated artifacts and release evidence

### 6.1 Main branch checks

The current `main` ref is still `ee853666ec98fde08273db0f83dad35f6829b227`.

The first 100 check-run records returned for that SHA include 60 failures, 35 successes and 5 skipped checks. The API reports 156 check-run records in total; the 60/35/5 breakdown describes the first returned page, not all 156 records.

A recent Workers Build check for `fabric` on the main SHA failed. Recent main-branch workflow logs also show:
- `health-check` cannot start because required GitHub Actions configuration values are missing: `SUPABASE_URL`, `PLATFORM_HEALTH_CRON_SECRET`, and `PAYSTACK_RECONCILE_CRON_SECRET`.
- Production verification reports missing `SUPABASE_URL` / `SUPABASE_KEY` in the workflow environment and therefore does not produce a production verification report.
- The Unified Contract and Engineering Gate has failed in recent runs.

These are observations about the CI environment and evidence path. They do not prove that production secrets are absent from Cloudflare or Supabase. Do not copy secrets into this report or request them in chat.

### 6.2 Documentation PR #948 check evidence

The latest observed PR #948 run has:
- CI: Edge Functions Type Check failed; Build and Playwright E2E were skipped.
- Operationalization: failed because the job generated repository changes that were not committed to the source branch.
- The operationalization diff included 11 files and 703 insertions / 60 deletions, including the enforcement registry, store-readiness script, staff column helper, generated Supabase index/policy/RPC/schema/trigger manifests, production contract, migration seed and regression test.

The Edge Functions type-check log ends with a Deno dependency/lockfile resolution failure. This needs a reproducible lockfile and source-resolution fix, not a bypass.

**Interpretation:** generated contract/manifests are not consistently reproducible from the committed source. This is a release-integrity problem and should be fixed as a shared platform concern before the consolidated release.

### 6.3 CI requirements to add to the master plan

- Deterministic Deno and Node dependency resolution.
- Generated-artifact freshness checks with a documented regeneration command.
- A clear rule for which generated manifests are committed and how they are verified.
- CI workflows must not silently write changes and then fail without actionable artifacts.
- Distinguish missing CI secrets/configuration from application defects.
- Ensure critical gates run on the actual release candidate branch and exact SHA.
- Build and E2E must not be silently skipped in a candidate certification.
- Record test result, exact commit SHA, environment, timestamp and artifact for every certification.

## 7. Existing architecture and governance assets

The repository already contains substantial architecture material. Consolidate and reconcile these rather than creating competing specifications:

- `docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md`
- `docs/architecture/AVENIZE_MASTER_PRODUCT_ARCHITECTURE.md`
- `docs/architecture/AVENIZE_ENGINEERING_CONSTITUTION.md`
- `docs/architecture/SUBSYSTEM_INVENTORY.md`
- `docs/ALL_USER_TOOL_COVERAGE.md`
- `docs/IN_APP_CAPABILITY_GAP_LEDGER.md`
- `docs/REPO_CAPABILITY_CONSOLIDATION_PLAN.md`
- `docs/ROADMAP.md`
- `docs/OPERATING_BACKBONE_ANALYSIS.md`
- `docs/domains/ONBOARDING.md`
- `docs/commercial/MARKETPLACE_MONETIZATION.md`
- `docs/operations/ADS_READINESS.md`
- `docs/architecture/AVENIZE_INFRASTRUCTURE_2030_STAGED_ROADMAP.md` (PR #921)
- `docs/architecture/AVENIZE_THREE_STAGE_COMPLETE_BUILD_PLAN.md` (PR #948)
- `docs/commercial/B2B_VISIBILITY_DISCOVERY_GROWTH_NETWORK.md` (PR #948)

Historical documentation has conflicting readiness descriptions. For example, `FEATURE_REVIEW.md` and `ROADMAP.md` have described some surfaces differently. No readiness claim should be carried forward without source-level, test-level and production evidence.

### Required documentation governance

Establish this hierarchy:
1. Avenize Product Constitution.
2. Master Architecture and Domain Boundaries.
3. Master Requirements and Implementation Register.
4. Domain/workstream specifications.
5. Engineering tasks and PRs.
6. Test, certification and production evidence.

Every requirement needs a unique ID, owner, user outcome, stage, priority, functional depth, lifecycle scenarios, dependencies, data/API/permission impacts, failure handling, acceptance criteria, tests and evidence.

## 8. Risk register

| ID | Risk | Priority | Evidence | Required action |
|---|---|---|---|---|
| AUD-001 | Competing Customer One candidates | P0 | #870/#909: 78 shared files; divergent branch histories | Select one canonical candidate after full diff review |
| AUD-002 | Onboarding logic split across PRs | P0 | #909/#922/#936/#939 shared files | Consolidate signup, invitation, membership and onboarding into one flow |
| AUD-003 | Duplicate public-booking migration | P0 | #943/#944 identical 122-line migration | Keep one migration and one canonical RPC implementation |
| AUD-004 | Generated contract/manifests drift | P0 | PR #948 operationalization modifies 11 generated/source files | Make generation deterministic and add freshness gate |
| AUD-005 | CI environment lacks required health-check configuration | P0 | Main health-check logs | Configure through approved secret-management process; never bypass |
| AUD-006 | Release checks are not consistently green | P0 | Main and PR #948 check evidence | Repair failing gates and certify exact release SHA |
| AUD-007 | Large non-main PR dependency chains | P1 | 74 non-main base PRs | Build dependency graph and integrate in controlled order |
| AUD-008 | Stale work obscures current scope | P1 | 119 PRs not updated for >30 days | Review each for unique value, supersession and current relevance |
| AUD-009 | Excessive parallel branches | P1 | At least 300 branch names in first three pages | Map PR-to-branch ownership; archive only after disposition |
| AUD-010 | Conflicting readiness claims | P1 | Existing docs and candidate descriptions | Evidence-backed feature certification register |
| AUD-011 | Production deployment target not independently established | P0 | No live Cloudflare route/Worker SHA proof in this audit | Separate read-only production verification before release planning |
| AUD-012 | Live database and RLS state not established | P0 | GitHub source alone cannot prove applied migration state | Read-only schema/migration/RLS inspection and independent verification |
| AUD-013 | Test execution not reproducible on candidate | P0 | Deno check, build/E2E skip, missing CI config | Restore deterministic CI and complete candidate test matrix |
| AUD-014 | Customer-facing B2B promotion can be confused with Avenize acquisition Ads Gate | P1 | Product scope discussions and docs | Keep two distinct products, requirements and certification gates |

## 9. What is confirmed, and what remains unverified

### Confirmed from repository evidence
- Correct repository and current main ref.
- Open PR volume, draft/ready split, non-main base count and stale count.
- High-impact file overlap and dependency relationships for the inspected PRs.
- Identical public-booking migration patch in #943 and #944.
- Main and PR #948 CI failure evidence described above.
- Existing architecture documentation inventory.

### Not established by this GitHub audit
- Current Cloudflare production route mapping and active Worker deployment SHA.
- Whether the live production app is serving the same code as the repository's main branch.
- Live Supabase schema, RLS policies, applied migration ledger and edge-function deployment state.
- Current production secrets, provider credentials, email delivery status and Paystack configuration.
- Whether a real customer can complete the entire journey in the currently deployed app.
- Current live Ads Gate GO/NO-GO status from fresh external evidence.
- Complete feature-by-feature runtime quality, accessibility, performance and mobile behaviour.
- Whether any old PR's unique code has already been deployed by a separate release path.

These require read-only access to the authoritative production systems and controlled test accounts. Do not infer them from code, a green unit test or a PR description.

## 10. Recommended workstream disposition

| Workstream | Immediate disposition |
|---|---|
| Customer One | Freeze new onboarding feature work; reconcile #870/#909/#922/#936/#939 and select one candidate |
| Quick wins | Compare #944 against the selected Customer One base; separate independent fixes from shared files and migrations |
| Public booking security | Consolidate #939/#943/#944 into one implementation and one migration |
| CI/release gates | Fix generated-artifact drift, Deno lock resolution and missing CI configuration evidence |
| Playbooks/HR | Preserve #945→#946→#947 dependency order; review for scope overlap with People and Knowledge |
| Human Business Layer | Preserve #920→#923→#926 chain; validate evidence provenance and avoid duplicate CRM features |
| Ads Gate | Reconcile existing #865/#776/#772/#778 and current readiness docs; do not equate this with customer B2B promotion |
| Design/branding | Select one canonical design system implementation; compare current main and candidate branch results before further redesign |
| Legacy/stale PRs | Review unique changes and dependencies; do not mass-close based on age |
| B2B growth network | Keep #948 as a product architecture input; maintain separation between business promotion and Avenize's own acquisition |

## 11. Phase 0 exit criteria

Repository/workstream reconciliation is ready to close only when:
- [x] Correct repository and main SHA are recorded.
- [x] Open PRs are enumerated through all three result pages.
- [x] Major Customer One, onboarding, public-booking, playbook and Human Business Layer overlaps are identified.
- [x] Selected CI failures and generated-artifact drift are evidenced.
- [ ] All 289 PRs have an explicit retain / integrate / supersede / close / defer disposition.
- [ ] Every non-main PR dependency is mapped to its parent and integration order.
- [ ] A canonical Customer One candidate is selected and independently reviewed.
- [ ] Read-only production and database baselines are captured.
- [ ] A single master requirements register is reconciled with existing feature registries and architecture documents.

The first four criteria are complete. The remaining criteria are intentionally not marked complete.

## 12. Next execution order

1. Complete PR disposition and dependency graph.
2. Complete source inventory by domain and map existing implementation to the feature registry.
3. Establish read-only production and database baselines.
4. Reconcile architecture documents into one authority and one master requirements register.
5. Complete product depth, lifecycle, industry, role, integration and exception coverage.
6. Approve the three-stage implementation plan and release acceptance criteria.
7. Only then resume the consolidated coding programme.

**Release rule:** development commits and test builds may happen throughout implementation. Production deployment remains deferred until the approved coding scope is complete, the consolidated candidate is fully tested and independently certified, and the owner explicitly approves the one planned production deployment.


## 13. Expanded PR age and dependency map

A second pass grouped every non-main-base PR by its base branch and calculated the age distribution from the PR's `updated_at` value.

### PR age distribution

| Last updated before audit | Count |
|---|---:|
| Within 7 days | 35 |
| 7–30 days | 137 |
| 31–60 days | 119 |
| 61–90 days | 0 |
| More than 90 days | 0 |
| **Total** | **289** |

The 119 PRs described as stale in this report are specifically those not updated for more than 30 days. They are not necessarily abandoned; they require an owner and an explicit disposition.

### Largest non-main dependency groups

| Base branch | Dependent open PRs | Notes |
|---|---:|---|
| `reconcile/pre-ads-final-certification` | 16 | Largest historical chain; includes #610, whose own title records a rehearsed NO-GO candidate |
| `feat/human-business-wrapped-story-20261206` | 5 | Wrapped, CRM relationship, attendance and performance follow-ons |
| `fix/brand-closeout-mainline-20261203` | 5 | Customer One follow-on fixes |
| `chore/behaviour-preserving-simplification` | 4 | UX, migration and typography changes |
| `redesign/workspace-experience-increment-3` | 3 | Design and release-certificate work |
| `redesign/lean-closeout` | 3 | Experience, responsive shell and security work |
| `work/rust-gpui-workspace-surfaces-clean-base-20261115` | 2 | Desktop/mobile shared-core work |
| `feat/avenize-x-performance-baseline-20261126` | 2 | Redirect/performance follow-ons |
| `fix/issue-614-convergence-provenance` | 2 | Convergence evidence follow-ons |
| `release/ads-gate-integrated-candidate-20261117` | 2 | Ads Gate product integration chain |
| `engineering/build-your-own-x-lab-20261109` | 2 | Engineering research documents |

The remaining non-main PRs each depend on their own intermediate branch, including the Playbooks/HR chain, Public Booking RPC, Human Business Layer foundation, support command centre, agent workforce, security redaction, marketplace/catalog authorization and multiple older release/design branches.

**Key control:** 74 PRs target non-main branches across 41 distinct parent refs. A PR's base branch is part of its delivery contract. Do not retarget all of them to `main` automatically; that can discard required parent changes or produce a misleading diff. Each chain needs a parent/child map and a deliberate integration sequence.

### Ready-for-review PRs

Only 16 of the 289 open PRs are not marked draft. This includes #870 and #936, but also older dependency and release items. Ready status is a GitHub workflow state, not a certification result. Each still requires current diff, test, security and dependency review.

## 14. Audit document delivery record

- Audit report branch: `docs/project-baseline-audit-20261213`.
- Audit report commit: `f69a2f32f74b017bde08ac56748baf58e664f3f6`.
- Draft review PR: [#950 — Avenize project baseline and workstream reconciliation](https://github.com/River-Ways/fabric/pull/950).
- PR #950 is documentation-only and remains unmerged. Its checks were queued/in progress at the time of this audit snapshot; no green result is claimed.


### PR #950 check status update

The audit report's draft PR is [#950](https://github.com/River-Ways/fabric/pull/950). Its latest head after the dependency-map update is `8cdf412b5bbd39121d2e8f2a1c8954ff63abd30f`. The observed workflow runs were still associated with the earlier head `f69a2f32f74b017bde08ac56748baf58e664f3f6`; therefore the updated report commit has no verified green CI result.

On that earlier head, the following checks failed:
- **Brand Constitution** — gate failure; root cause not fully isolated in this audit.
- **Operationalization** — generated 11-file working-tree drift (same class of issue observed on #948).
- **Dependency Review** — configuration rejected the `deny-licenses` value `GPL-2.0;GPL-3.0` as invalid input.
- **Launch Security** — static 20-point audit returned a blocked verdict and warnings; not a GO.
Other observed checks included successes and still-running jobs. Do not treat this draft audit PR as certified or merge-ready. These failures are evidence about repository-wide gates/configuration, not evidence that the documentation itself changes application behaviour.


## 15. Complete open-PR metadata inventory

A machine-readable inventory has been added at [`AVENIZE_OPEN_PR_INVENTORY_2026-12-13.csv`](AVENIZE_OPEN_PR_INVENTORY_2026-12-13.csv).

- The initial baseline contained 289 open PRs before this audit's documentation PR was created.
- A new software-factory PR #949 appeared during the audit, and this audit's own PR is #950.
- The refreshed inventory therefore contains **291 open PR records**, including #949 and #950.
- Each row records PR number/title, base/head branch, draft state, last update, age at the audit date, changed-file count, additions/deletions and a preliminary review action.
- Every row is explicitly marked `METADATA_ONLY_NOT_CERTIFIED`. The inventory does not pretend that all 291 diffs have received code review.

### Newly observed PR #949

[PR #949 — Governed Avenize Software Factory foundation](https://github.com/River-Ways/fabric/pull/949) is a five-file, 15-commit draft PR with 340 additions and 13 deletions. It adds an operating contract, a deterministic factory configuration gate and tests. Its description explicitly says test execution has not yet been performed and it does not introduce a new database, provider, secret, deployment or persistent agent runtime.

**Disposition:** retain for architecture review, not implementation approval. Assess it against the existing Avenize engineering delivery system, agent harness, role definitions and governance documents. Avoid introducing a second queue, duplicate roles or an unactivated autonomous runtime.

### Audit PR head and CI evidence

The latest audit PR #950 head after adding the full CSV inventory is `d97a504f825b2d7223483b1b75fc94170ca7efcc`. The observed CI failures above were run against an earlier head, not this latest commit. No current-head green CI evidence has been observed. PR #950 remains draft and unmerged.

### Final audit snapshot correction

The report and CSV inventory were subsequently committed again. The previously cited `d97a504f...` and `09ec6ee...` values identify intermediate revisions, not the final audit branch head. Use the live head shown on [PR #950](https://github.com/River-Ways/fabric/pull/950) as the current SHA. The CSV was re-fetched and verified at 291 data rows plus its header. CI for the final head remains unverified.


## 16. Architecture-document reconciliation findings

A source review of the existing architecture documents shows that Avenize already has a strong set of governing principles and capability maps. The problem is that some are historical snapshots and others are current planning artifacts. They must be reconciled before another architecture document is treated as authoritative.

### 16.1 Canonical architecture is historically pinned

`docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md`, `docs/architecture/AVENIZE_MASTER_PRODUCT_ARCHITECTURE.md`, and `docs/architecture/SUBSYSTEM_INVENTORY.md` are Version 1.0 / audit artifacts dated **2026-08-24**, verified against main SHA `93ed1b0`.

The subsystem inventory's evidence snapshot reports:
- 225 tables, 19 RPCs and 4 storage buckets;
- 723/723 Vitest tests at that historical baseline;
- 946 contract objects;
- several subsystems classified COMPLETE or COMPLETE code-side/deploy-gated;
- Search and Mobile classified PARTIAL;
- Production DB sync BLOCKED by credentials.

Those counts and classifications are historical. Current main is `ee853666`, and later source/PR work has changed onboarding, booking security, manifests, CI, design, HR, CRM and other areas. Do not reuse the August classifications as current status.

### 16.2 Direct product and readiness contradictions

| Existing source | Statement | Conflicting newer evidence / decision needed |
|---|---|---|
| `docs/ROADMAP.md` | Built-in accounting is "Not Planning"; finance is described largely as Naira invoices/payments | The capability consolidation plan treats finance/accounting, ledger integrity, reconciliation and multi-currency as core capability families; reconcile whether Avenize owns accounting or integrates externally |
| `docs/ROADMAP.md` | Native desktop app is "Not Planning"; PWA covers desktop | Open Rust/GPUI desktop and shared-core work exists (#722, #715, #860, #727); decide whether these are experiments, future direction or work to retire |
| `docs/ROADMAP.md` | Mobile app ETA 2025; push notifications and other integrations have 2024 ETAs | The roadmap is dated in the past and new PWA/mobile distribution work exists (#941); replace stale dates with current decisions and status |
| `docs/ROADMAP.md` | AI Copilot and receipt OCR are "Coming Soon" with 2024 ETAs | The August subsystem inventory already labels Business Brain and receipt OCR code-side complete/deploy-gated; verify current journeys and remove obsolete status |
| `docs/architecture/SUBSYSTEM_INVENTORY.md` | Onboarding and RLS/permissions marked COMPLETE | Current PRs #909/#922/#936/#939 continue changing signup, invitations, membership activation and authorization; status needs fresh journey proof |
| `docs/architecture/SUBSYSTEM_INVENTORY.md` | Design system COMPLETE (burning down) | Multiple later redesign/token branches and current UX concerns remain; inspect the actual current app and certify the canonical design system |
| `docs/architecture/AVENIZE_MASTER_PRODUCT_ARCHITECTURE.md` | Public surfaces limited to marketing, signup, booking, quote and signing | The B2B business showcase/discovery architecture is now a distinct planned public surface; its privacy/publication and moderation model must be added to the canonical architecture before implementation |

### 16.3 Existing gap ledger is valuable but not complete

`docs/IN_APP_CAPABILITY_GAP_LEDGER.md` explicitly says it is an initial source-evidence ledger, not production certification. It contains 16 capability findings:
- 9 rows marked closed/fixed/tested (including one confirmed source defect fixed);
- 3 rows where a foundation exists but the user journey remains unverified;
- 1 cross-department handoff risk where the product journey is not proven;
- 2 rows blocked/not verified here (financial reconciliation and production release truth);
- 1 additional residual data-model concern recorded outside the primary findings table.

It also records 20 RLS-enabled deny-all tables at its inspected baseline, including 14 with no frontend or Edge Function references at that time. That is an owner decision/data-model review, not permission to open those tables. Re-run the analysis against current main and live schema before carrying this finding forward.

### 16.4 Existing coverage and consolidation plans should be reused

- `docs/ALL_USER_TOOL_COVERAGE.md` already has a role matrix for owner/executive, admin, manager/lead, employee, specialist and external/client users. It correctly warns that source presence does not prove the journey.
- `docs/REPO_CAPABILITY_CONSOLIDATION_PLAN.md` already maps 20 capability families and sets the rule: business capability + complete lifecycle, reuse canonical tables and avoid duplicate systems.
- `docs/IN_APP_CAPABILITY_GAP_LEDGER.md` supplies an evidence-based status vocabulary.
- The Product Constitution supplies the governing principles: truth before action, one source of truth, composition over creation, RLS/authorization boundaries and journey-level completion.

**Architecture decision:** do not create another standalone feature map or product constitution. Reconcile these existing assets into one versioned Master Product and Technical Architecture, one requirements register, and one evidence-backed capability status register. Preserve the original source documents and record supersession links.

### 16.5 Missing proof areas to carry into the next architecture audit

The existing documents do not yet provide one reconciled, current, evidence-backed view of:
- industry/sub-industry taxonomy and specialist workflow coverage;
- complete business lifecycle scenarios, including failure, retry, reversal and recovery paths;
- offline-first behaviour and per-domain synchronization/conflict contracts;
- cross-module event ownership, idempotency and data lineage;
- tenant/workspace/branch/multi-business/partner access matrix;
- public/private business-profile publication, moderation and takedown lifecycle;
- B2B discovery, sponsored placement, promotion measurement and marketplace transaction boundaries;
- regional tax, accounting, privacy, data-residency and regulatory extension points;
- AI/agent evaluation, permission enforcement, provenance, human approval and rollback;
- support, disputes, moderation, SLAs and partner operational ownership.

These are **coverage gaps in the consolidated specification**, not proof that no code or partial document exists. Each must be searched and reconciled before being marked missing or sent to implementation.

**Inventory snapshot note:** the CSV is a point-in-time snapshot created after PRs #949 and #950 appeared. Because #950 is itself the audit PR, its row reflects the PR metadata at inventory-generation time; subsequent additions to #950 are not retroactively reflected. The CSV is an inventory artifact, not a live query.


## 17. Read-only production infrastructure and database audit

This section adds live control-plane evidence. All calls in this section were read-only. No Cloudflare, Supabase, DNS, route, database, secret or deployment setting was changed.

### 17.1 GitHub mainline age

The audited main SHA `ee853666ec98fde08273db0f83dad35f6829b227` was committed **2026-11-26 21:55:49 UTC**. This is the current default-branch ref observed during the audit, not a December 13 code commit. The PR queue and active development branches have moved substantially beyond this mainline snapshot.

**Risk:** code reviews, PR bases, CI and release evidence must be reconciled against this exact main SHA before integration. Do not assume recent PR activity has reached main.

### 17.2 Cloudflare production routing

Read-only Cloudflare account and zone inspection confirms:
- The `avenize.com` zone is active and not paused.
- `avenize.com/*` routes to Worker **`avenize`**.
- `app.avenize.com/*` routes to Worker **`avenize`**.
- The `fabric` Worker has no active zone routes in the returned script inventory.
- The current `avenize` deployment is at 100% traffic on Worker version 3, deployed **2026-12-03 14:21 UTC**.
- The `avenize` Worker source extracted from its deployed source map matches the current main-branch `cloudflare/worker.ts` byte-for-byte (10,823 characters).
- The Worker has an `ASSETS` binding. The source comparison proves the Worker control code, but does not independently prove that the static SPA asset bundle was built from the same Git SHA.

**Important correction:** the previously discussed production route switch from `fabric` to `avenize` is already reflected in the live Cloudflare route configuration. Do not repeat that route change. It is not a pending deployment task.

The Cloudflare account's account-level `enforce_twofactor` setting is **false**. This does not prove that the account owner has no MFA, but it means the account is not enforcing two-factor authentication at the account setting level. Treat this as a security-hardening item; do not change it without the owner's approval.

### 17.3 Supabase project inventory

Two active/healthy projects were discovered:

| Environment | Region | Database engine | Applied migration records |
|---|---|---|---:|
| Production project (the project ref referenced by the canonical architecture) | eu-north-1 | PostgreSQL 17.6.1.155 | 495 |
| `avenize-staging` | eu-west-1 | PostgreSQL 17.11.0.003 | 3 |

Production's latest applied migration record is version `20261203110734`, named `20261203120000_beta_feedback_insert_policy`.

The staging project has only three migration records, dated November 17 and November 27, and none of their migration version IDs match the production ledger. It is therefore **not a migration-synchronized copy of production** and must not be treated as a reliable production-parity test environment without a deliberate reconciliation.

The current main branch contains 469 migration files, compared with 495 applied production migration records. The repository file names and live migration ledger names do not map one-to-one under a simple name comparison. This count difference alone does not prove exactly 26 missing files; it does prove that a canonical source-to-live migration mapping is not yet established.

**P0 requirement:** generate a complete migration reconciliation by stable migration identity and SQL checksum, including renamed/baselined migrations, migrations applied outside the current repository history, and source migrations not present in the live ledger. Do not run, replay, renumber or apply migrations as part of this audit.

### 17.4 Live schema and Edge Function footprint

Read-only metadata reports:
- 594 tables across non-system schemas.
- 538 tables in `public`; all 538 have RLS enabled and none are RLS-disabled.
- 570 tables across the returned schemas have RLS enabled; 24 RLS-disabled relations are in platform-managed/internal schemas such as `auth`, `vault`, `net`, `realtime`, `extensions` and `supabase_migrations`. These require schema-aware classification, not a blanket RLS change.
- 39 deployed Supabase Edge Functions are reported ACTIVE.

This differs from the August 24 subsystem inventory's 12 Edge Functions and older schema counts. The old inventory must be refreshed rather than copied forward.

### 17.5 Supabase security and performance advisor findings

The current project issue scan returned warnings/information, not a confirmed critical-severity incident. Findings include:

| Advisor finding | Affected count | Assessment |
|---|---:|---|
| Public executable SECURITY DEFINER functions | 14 | Review each function's intended public contract, token checks, data returned and mutation scope |
| Authenticated executable SECURITY DEFINER functions | 323 | Large privileged RPC surface; verify membership guards, role checks, search paths and grants |
| SECURITY DEFINER functions without function-level search_path | 0 | Positive control from the catalog query |
| Leaked password protection disabled | 1 | Auth hardening required; do not change without owner approval and rollout plan |
| Auth RLS initplan warnings | 215 | Performance optimization backlog |
| Multiple permissive policies | 1,073 | Policy overlap and query-planning review; do not remove policies by count alone |
| Unindexed foreign keys | 455 | Performance and write-amplification review |
| Unused indexes | 325 | Validate workload and retention before any removal |
| RLS enabled with no policy | 1 | `public.security_audit_log`; matches the documented deny-all posture, but confirm intended service/admin read path |

The 14 anon-executable SECURITY DEFINER functions include token-oriented public portal, quote and signature flows as well as public pricing/currency lookup. Their presence is not automatically a vulnerability; each must be reviewed for token entropy, expiry, replay resistance, data minimization, caller scope and safe state transitions. The 323 authenticated-executable SECURITY DEFINER functions similarly require a systematic authorization audit.

A catalog query found 560 SECURITY DEFINER functions in `public`, of which 14 are executable by `anon` and 323 by `authenticated`; none were missing a function-level search_path setting. This is a more precise baseline than treating every linter warning as a confirmed exploit.

### 17.6 Production verification still not complete

The read-only control-plane baseline now confirms routing, Worker identity/version, source parity for the Worker file, project identity/status, migration counts, table/RLS counts, Edge Function count and advisor findings.

Still unverified:
- Exact static asset bundle/build SHA served by the current Worker.
- Full migration file-to-ledger reconciliation and schema diff.
- Every SECURITY DEFINER function's effective authorization contract.
- RLS policy correctness across all business and platform tables.
- Edge Function runtime health and secret configuration.
- Authenticated owner/invitee/customer journeys in the deployed app.
- Payment initiation, provider verification, webhook idempotency, ledger and entitlement end-to-end in a controlled environment.
- Current backup/PITR, restore drill, RPO/RTO and production incident readiness.

Do not convert these findings into automatic production changes. They become explicit audit work items with acceptance tests and evidence requirements.


### 17.3.1 Migration identity comparison — high-risk reconciliation gap

A literal comparison of the production migration version IDs with the timestamp prefixes of the current main-branch migration filenames found:
- 469 migration files in main;
- 316 source files with a 14-digit timestamp prefix;
- 495 applied production migration records;
- only 63 exact timestamp-prefix matches;
- 432 production version IDs not represented by a current source filename prefix;
- 253 timestamped source files whose prefix is not present in the production ledger.

This is a **source-to-live migration identity mismatch signal**, not proof that 432 migrations are missing from the repository or that 253 source migrations should be applied. The repository contains legacy/baselined files, renamed migrations and custom ordering conventions, so a literal prefix comparison is not sufficient to decide what is safe to apply.

It is nevertheless a P0 release-control gap: the project currently lacks a demonstrated one-to-one reconciliation from the migration files that would ship in the release to the migrations actually applied in production. Build a signed mapping of source file → stable migration identity → checksum → production ledger record → resulting schema objects. Do not rename, reapply, delete, squash or replay production migrations until that mapping is independently reviewed.


### 17.5.1 Anonymous SECURITY DEFINER endpoint review — targeted privacy checks

The 14 anonymous-executable functions were inspected at the definition level. Many are intentional public/token workflows rather than ordinary tenant APIs:
- Public pricing/country/currency lookups expose catalog information.
- Quote lookup and quote response use an access token, enforce a minimum token length, and check expiry/state.
- Portal invitation/session functions use opaque tokens and expiry/status checks.
- Signature view/decline/record functions use signer tokens and request/signer state checks.

This confirms why the advisor warning must not trigger a blanket revoke. These endpoints need an explicit public API inventory and per-function acceptance tests.

Two targeted privacy/validation questions require follow-up:
1. `get_signature_request_by_token` returns an `all_signers` array containing other signers' names, email addresses, statuses and signature-image URLs to a caller presenting one signer's token. Confirm that cross-signer visibility is an intentional, consented part of the signing experience; otherwise narrow the response to the authorized signer or an approved disclosure set.
2. `record_signature` accepts `p_signature_image_url` from the caller and stores it. Confirm that the UI/Edge/storage path guarantees this is a controlled private-storage object or otherwise validates the allowed URL scheme/host/path. A token alone does not establish that an arbitrary URL is safe to render later.

These are privacy and input-validation review items, not a declaration of an exploitable vulnerability. No function grants or definitions were changed.


## 18. Application source inventory and live Edge Function reconciliation

### 18.1 Current application surface size

A read-only source inventory of main reports:
- 157 page modules in `src/pages`;
- 180 distinct route path declarations in `src/App.tsx` (including public and authenticated application routes);
- 63 direct component files plus nested component directories;
- 170 files in `src/lib`;
- 24 domain specification files;
- 36 Edge Function source directories, excluding `_shared`.

This confirms Avenize already has a very broad application surface. The next task is not to create more pages indiscriminately; it is to map every route/page to a canonical capability, user role, domain service, data contract, permission model and lifecycle acceptance test.

The current route map includes internal CRM, finance, accounting, HR, appraisals, payroll, operations, inventory, projects, procurement, knowledge, documents, analytics, intelligence, automation, governance and admin surfaces. It also includes public booking, lead, industry, quote, signing, invitation and portal routes. It does not currently expose an obvious public individual-business showcase or public B2B marketplace route. Those remain planned growth-ecosystem capabilities, not proven shipped features.

### 18.2 Design-system source findings

`src/main.tsx` imports one global stylesheet entry point, `src/styles/avenize.css`. That entry point imports `index.css` plus eight Avenize stylesheet layers in an explicit cascade order.

A static scan of the nine active stylesheet files found:
- 88,190 characters of CSS;
- 180 custom-property declarations representing 123 distinct variable names;
- 37 variable names with repeated declarations (some repeated within a single file, some across layers);
- 205 hard-coded hexadecimal colour literals.

The repository has 13 Avenize stylesheet files in total; four are not imported by the main global entry point and need to be classified as legacy, component-specific or intentionally unused. This scan does not prove every repeated token is a visual conflict, but it confirms that token ownership, cascade precedence and dead stylesheet cleanup need a dedicated design-system consolidation pass.

### 18.3 Source manifest vs generated deployment inventory vs live functions

The current source manifest `supabase/constitution/edge-function-manifest.json` contains **36** function names, matching the 36 function source directories. The live production project reports **39 ACTIVE** functions.

Set comparison:
- 35 functions are present in both source and live.
- 4 live functions have no source directory in current main: `process-crm-activity`, `refresh-deal-follow-through`, `refresh-deal-risk`, `send-welcome-email`.
- 1 source function is not deployed live: `maxkb-knowledge`.

The generated `governance/edge_deployment_plan.json` says `total_in_manifest: 12`, and `governance/edge_inventory.json` records 1 deployed, 11 missing and 6 legacy extras. Those generated inventory files and the August 25 Governance Certification Report are stale relative to the current 36-entry manifest and the live 39-function inventory.

The deployment plan generator reads the 36-entry source manifest, so the checked-in 12-entry generated plan is a concrete generated-artifact drift defect. It must be regenerated from a fresh live inventory and then independently verified. Do not use the stale 12/7/6 inventory to deploy, revoke, delete or deprecate any function.

### 18.4 Legacy live functions and the welcome-email concern

The four live-only functions correspond to legacy extras already documented in the repository's older governance plan. That plan says HOLD and prohibits deletion without a human decision. Preserve that rule.

The live `send-welcome-email` function is version 14 and currently reports `verify_jwt: true`. Its deployed code:
- accepts `email`, `fullName` and `businessName` from the request body;
- sends through the Resend API using a service-level key;
- does not independently call `auth.getUser`, verify the recipient belongs to the authenticated user, verify a signup event, check business membership, enforce idempotency or rate-limit sends;
- interpolates `firstName` and `businessName` into HTML without escaping;
- has a source comment instructing deployment with `--no-verify-jwt`, which conflicts with the live `verify_jwt: true` setting.

The old governance plan says this function is not frontend-referenced and is hypothesised to be superseded by `email-service`. Its current app call path was not found in the inspected main AuthCallback/Signup/Onboarding files.

**Risk assessment:** any valid authenticated caller able to invoke this deployed function may be able to send a welcome-themed email to an arbitrary recipient with caller-controlled HTML content. This creates email-abuse, brand-impersonation and content-injection risk. This is a high-priority security review item, not proof of observed abuse.

**Required handling:** confirm no legitimate production caller remains; inspect provider logs and invocation telemetry; compare with the canonical `email-service` template/ledger workflow; then propose an approved disable/hardening action with rollback. Do not delete or change the live function during the audit.

The other three live-only functions are also not in current main source. Their deployed code performs JWT/user and staff lookups, but their business authorization and intended replacement by `execute-automation` must be independently validated before any deprecation decision.

### 18.5 Required source-to-live function certification

For every Edge Function, the master register must record:
- source path and source commit;
- manifest membership and owner;
- live deployment status, version and code hash;
- JWT verification setting and caller model;
- required secrets by name (never values);
- authorization and tenant boundary;
- frontend, webhook, cron or internal callers;
- idempotency, rate limits, retries and observability;
- supersession status and approved deprecation decision.

The function manifest, generated deployment plan, live inventory and source directory must be generated/reconciled by one deterministic process. A function cannot be certified merely because it returns HTTP 200 to an OPTIONS probe.


## 19. Current audit-PR CI evidence (final observed head)

The audit PR #950 is documentation-only (two files: this report and the CSV inventory; no application code). On its observed head `eb27c9a2aac1383b3126dbdc26a671ffb5305b0d`, GitHub reported:

| Check | Result | Observed detail |
|---|---|---|
| Avenize Agent Harness Gate | PASS | Passed |
| Standalone Feature Completeness Gate | PASS | Passed |
| Dependency Review | FAIL | The configured `deny-licenses: GPL-2.0;GPL-3.0` is rejected as invalid input |
| ASAL-5 Security Gate | FAIL | 1,138 warnings and 0 errors were reported; gate exits non-zero |
| Avenize Launch Security | FAIL / BLOCKED | 20-point security audit returned a BLOCKED verdict plus warnings; not a GO |
| Avenize Brand Constitution | FAIL | Gate exits non-zero; root cause not isolated in this pass |
| CI | PENDING | No final result observed at snapshot time |
| CodeQL | IN PROGRESS | No final result observed |
| UX Tests | IN PROGRESS | No final result observed |
| Avenize Chain Verification | IN PROGRESS | No final result observed |

The 1,138 warning report includes React effect dependency/state-update patterns, unused imports, render-time component creation and similar source-quality findings across pages such as Reports, Leads, CommentsAndTimeline, People, Appraisals, Operations and BusinessInfrastructure. The report records the aggregate; it does not claim every warning is a security defect.

**Decision:** PR #950 remains draft and unmerged. Its failed checks are not to be bypassed to merge an audit document. Resolve the underlying repository gate/configuration issues in the planned CI/release workstream, then rerun checks against the final exact head.


## 20. Stage 1 identity and onboarding source audit

This pass inspected `Signup.tsx`, `AuthCallback.tsx`, `Onboarding.tsx`, `Join.tsx`, `AuthContext.tsx`, `BusinessContext.tsx` and `OnboardingGate.tsx` on main.

### 20.1 Owner self-signup has two different journeys

- Email/password signup calls `createBusinessAndOwner()` from `Signup.tsx` when a session is available. After email confirmation, `AuthCallback.tsx` also calls `createBusinessAndOwner()` when `user_metadata.business_name` exists. Both paths route a successful owner directly to `/app`.
- Google/GitHub OAuth callback instead hydrates pre-signup context and routes the new user to `/onboarding`.
- The six-step `Onboarding.tsx` wizard collects business name, staff name, brand colour, industry and selected workspace tools, and persists workspace tool selection after business creation.

**Finding:** password/email and OAuth signup do not follow the same onboarding sequence. The email/password path can bypass the six-step wizard and its tool selection/personalisation. This is a journey-parity gap and a risk to the intended module-stack selection requirement. Decide the canonical owner journey and make all signup methods converge on it without creating the business twice.

### 20.2 Email-confirmed invite acceptance has a confirmed missing handoff

The current `Join.tsx` behaviour is:
- Load invitation details through `get_invite_info`.
- If signup immediately returns a session, call `accept_invite(p_token, p_staff_name)`, refresh membership and navigate to `/app`.
- If email confirmation is required, store the invite token, business name and role under `avenize_pending_invite` in localStorage, then show the confirmation-success screen. The confirmation redirect includes `?token=<inviteId>`.

The inspected `AuthCallback.tsx`:
- does not read the `token` query parameter;
- does not read `avenize_pending_invite`;
- does not call `accept_invite`;
- routes based on current membership and owner signup metadata, and otherwise sends the user to `/onboarding`.

A repository search found `avenize_pending_invite` only in `Join.tsx`; no consumer exists in the current main source.

**P0 confirmed defect:** when invite signup requires email confirmation, the invite token is stored and returned to the callback but no current source path consumes it to accept the invitation. The user may be routed into new-owner onboarding rather than joining the inviter's workspace. This can block invited users and can encourage unintended duplicate business creation.

**Required acceptance tests:**
- invited email confirmation accepts the original invitation and lands in the existing workspace;
- invite token is matched to the authenticated email and intended business;
- expired, revoked, used, malformed and replayed tokens fail safely;
- wrong-email sign-in cannot accept another person's invite;
- existing member, deactivated member and already-accepted invite are handled idempotently;
- assigned role, member kind and workspace permissions are preserved;
- no new business is created by the invitee flow.

### 20.3 Invited-user onboarding is too shallow for the stated product requirement

The immediate-session invite path displays business name, role and inviter, accepts the invite and routes directly to `/app`. It does not currently show a role/responsibility-specific onboarding sequence in the inspected Join flow.

**Coverage gap:** invited-user onboarding should explain the user's workspace, role, responsibilities, available modules, first assigned actions, communication norms and permission boundaries. This should be tailored to the invited role and remain distinct from owner business-creation onboarding.

### 20.4 Positive identity architecture already present

The source has several sound foundations that must be preserved:
- `AuthContext` has an explicit membership state machine (`loading`, `anonymous`, `onboarding_required`, `member`, `deactivated`, `error`).
- A staff lookup error is not treated as a new user; it becomes an explicit error state.
- `OnboardingGate` performs an additional server-side `resolve_current_user_context()` check before rendering the business-creation wizard, helping prevent returning members from being re-onboarded.
- Business creation is routed through the canonical `createBusinessAndOwner()` helper and a SECURITY DEFINER RPC rather than direct client inserts.
- `BusinessContext` supports multi-business/subsidiary access using `get_current_accessible_businesses()`; local selection only changes the UI context and does not grant server authorization.

### 20.5 Identity resolver and role contracts require a single traceable specification

The source currently calls:
- `get_current_membership()` from `AuthContext`;
- `resolve_current_user_context()` from `OnboardingGate` and onboarding preflight;
- `get_current_accessible_businesses()` from `BusinessContext`;
- `get_invite_info()` and `accept_invite()` from `Join`.

These can be separate functions, but they must agree on one membership state contract and fail-closed semantics. The role model also distinguishes `UserRole` values (owner/admin/manager/team_lead/staff) from `MemberKind` values (staff/consultant/vendor/expert/partner). The architecture must specify how member kind, business role, active role/persona, entitlements and module permissions compose without conflating them.

**Stage 1 priority:** fix and test the invite-confirmation handoff and converge owner signup methods onto one canonical onboarding journey before Customer One certification.


### 20.6 Live database contract confirms additional P0 identity defects

A read-only query against production function definitions and grants confirms:

**Invitation preview permission mismatch**
- `Join.tsx` calls `get_invite_info(invite_id)` before the invitee creates an account or signs in.
- Production `get_invite_info(text)` is SECURITY DEFINER but has `anon_exec = false` and `authenticated_exec = true`.
- The applied migration `20260914171401_security_harden_invite_token_entrypoints_v1` explicitly revokes execution from `anon` and grants it to `authenticated`.
- The older migration comment describes `get_invite_info` as public for the join page, but the later hardening migration changed the grant without the inspected Join page changing its pre-auth call.

**Confirmed P0 defect:** a logged-out invitee cannot call the RPC that loads the invitation details. The public Join page handles the RPC error by displaying the invitation as invalid. This blocks the normal unauthenticated invitation entry path before account creation.

**Membership resolver still fails open in production**
- Production `get_current_membership()`, `get_current_staff()` and `resolve_current_user_context()` still use `COALESCE(is_active, active, true)`.
- If both activity flags are NULL, these functions treat the member as active.
- The source contains `zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql`, intended to make the helpers fail closed, but that migration name is absent from the production applied migration ledger.
- The production definitions therefore do not match the intended current source security closure.

**Confirmed P0 security defect:** deactivated or inconsistent membership rows can be treated as active when both flags are NULL. The intended fail-closed closure migration is not recorded as applied. The fix must be validated against all membership resolver functions and deactivation/re-activation workflows before any production migration is considered.

**Authentication rate-limit control is not wired**
- The source `src/lib/authSecurity.ts` defines `checkAuthRateLimit`, `recordAuthFailure` and `resetAuthRateLimit`, but repository search found no consumer outside that module.
- In production, those three SECURITY DEFINER RPCs are executable by neither `anon` nor `authenticated`.
- The helper's comments describe fail-open behaviour when the RPC is unavailable.

**Finding:** this is not an effective client-side authentication rate-limit control as currently integrated. The source helper appears unused, and its RPC permissions would reject browser callers. Design a server-enforced rate-limit path and test it before treating brute-force protection as complete.

**Positive live authorization checks**
- `create_business_and_owner` is executable by authenticated users only and checks `auth.uid()`, existing membership and required account email.
- `accept_invite` is executable by authenticated users only; it checks `auth.uid()`, token length, expiry/unused state, invited-email equality and duplicate membership.
- `get_current_accessible_businesses` is authenticated-only and returns direct membership or active group-owner/group-admin organization scope.

These positive controls should be preserved while fixing the invitation preview and membership fail-open defects.


## 21. Audit completion state and release blockers

### Completed in this audit pass
- Repository identity, main SHA/date and full open-PR metadata inventory.
- High-risk PR overlap/dependency analysis for Customer One, onboarding, booking, playbooks and Human Business Layer.
- Existing product/architecture/roadmap document reconciliation.
- Read-only Cloudflare route and Worker deployment/source comparison.
- Read-only production and staging Supabase project, migration-ledger, table/RLS, Edge Function and advisor inventory.
- Source application surface inventory (pages, routes, components, libraries, domain docs and stylesheets).
- Stage 1 identity/onboarding source-flow review and targeted live RPC grant/function-definition review.
- Audit report and point-in-time PR inventory committed on a draft-only branch.

### Still open — not certified
- Full file-by-file review and disposition of all 291 open PRs. The CSV is metadata-only; high-risk candidates received deeper diff review.
- Source-to-production migration identity/checksum reconciliation.
- Full authorization review of 323 authenticated SECURITY DEFINER functions and 14 anonymous-executable functions.
- Complete RLS policy and cross-tenant negative-test coverage across the 538 public tables.
- All 39 live Edge Functions reconciled to source, manifest, caller, secrets-by-name and deprecation status.
- Production app static asset build SHA and authenticated end-to-end customer journeys.
- Production backup/PITR, restore drill, RPO/RTO and incident-response evidence.
- Complete product capability, lifecycle, industry, role and specialist workflow mapping.
- Full Customer One workflow certification and current Ads Gate external evidence.

### P0 findings that block Stage 1 certification
1. Public invite preview is called before login but the live `get_invite_info` RPC denies `anon`.
2. Email-confirmed invitation acceptance stores a token but no current callback code consumes it or calls `accept_invite`.
3. Production membership resolvers still use fail-open activity-flag coalescing; the intended fail-closed migration is not in the applied ledger.
4. Production migration identity cannot yet be reconciled to the current source migration set; staging has only three migration records and is not production-parity.
5. Live Edge Function inventory, current 36-entry manifest, generated 12-entry deployment plan and old governance inventory disagree.
6. The live legacy `send-welcome-email` function can be invoked by authenticated callers with caller-controlled recipient and HTML fields; it requires a controlled abuse/privacy review.
7. Mainline and release gates are not green; CI and security checks need deterministic, reproducible evidence.

### Release policy reaffirmed

No feature coding is started from this audit document. The findings enter the master requirements/defect register. Resolve the architecture and source-of-truth questions first, then complete the approved coding scope, run the full consolidated candidate test suite, independently certify it, and deploy once only after explicit owner approval.

This is a completed **baseline and high-risk architecture audit pass**, not a claim that every product feature, every PR, every function or every production journey has been fully certified.
