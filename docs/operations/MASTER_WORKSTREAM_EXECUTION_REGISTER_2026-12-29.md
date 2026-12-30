# Avenize Master Workstream Execution Register

**Register date:** 2026-12-30  
**Repository:** `River-Ways/fabric`  
**Integration baseline:** `integration/avenize-master-workstream-20261228` at `a1515e959dcb54e4d7258c7110ff831b89c7e49a` (2026-12-30 exact-head CI in progress; see latest continuation)
**Production baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227`  
**Purpose:** One continuity register for existing implementation, unresolved work, dependencies and closure evidence. This is not a claim that the inspected integration branch is released or production-certified.

## Operating rules

1. Preserve existing branches and PR history. Reconcile overlapping work; do not blindly merge or delete.
2. A PR, commit, passing source test or document is not production evidence.
3. Status vocabulary: **Active** (being changed); **Implemented / unverified** (source exists, required checks/evidence incomplete); **Blocked** (dependency prevents closure); **Verified** (specified tests passed at exact SHA); **Independently validated** (separate reviewer or test path); **Certified** (all acceptance evidence complete); **Released** (deployed and production-checked).
4. Do not mark a workstream closed until its customer outcome, authorization boundary, persistence, failure/recovery behavior and exact-SHA evidence pass.
5. No production customer-data mutation, live charge/refund, secret disclosure, DNS change or production cutover is authorized by this register.
6. Keep Vercel on Free/Hobby; do not upgrade or incur paid services without explicit approval. Do not use TinyFish for Avenize engineering or QA.
7. Keep River Ways platform administration separate from customer/business roles.

## Portfolio status at register creation

- `main` is at `ee853666ec98fde08273db0f83dad35f6829b227`.
- Master integration PR [#1164](https://github.com/River-Ways/fabric/pull/1164) is open/draft from `integration/avenize-master-workstream-20261228`, current head `1810b04981fbbae5ca34816811f70e8d0b1b6c03`.
- Payment/Ads candidate [#1200](https://github.com/River-Ways/fabric/pull/1200) is open/draft. Its head is a descendant candidate that must be reconciled with #1164; do not assume it is already included in #1164.
- At `8afc3f4`, fresh migration-chain verification passed both jobs. The first Journey 8 failure was a test-context defect; fixture lifecycle context was corrected in `fd61a81` / `f4d9ad8`. Follow-up commits added staff-row/auth-user immutability, verified staff-insert contexts for canonical business onboarding and subsidiary creation, legacy `bootstrap_business` retirement, service_role-only SSO provisioning, and invite normalization plus bounded expiry (`e7901c6` and final-order invite migration; tests `923952a`, `3c36502`, `1810b04`). On parent head `123667b`, migration apply reached onboarding, invite and subsidiary assertions, then failed only during teardown because `channel_members.staff_id` still referenced fixture staff; cleanup fixed in `894e883`. Python Security and Manifest Tests passed 36 tests; unit tests, lint, type checks and schema drift passed on that parent. Launch Security still flagged exact historical scanner fixtures; additional path-scoped exceptions and negative controls are now in `fa48330` / `228c2ac`. Exact-head reruns for `228c2ac` are pending; no current-head pass is claimed.
- The prior exact-head combined status at `3718d611` reported Vercel – fabric failure linking to the Free/Hobby build-rate-limit page; the new `8afc3f4` status has not yet been independently polled to completion. Keep the plan free; no Pro upgrade. Combined Preview remains unavailable until the provider limit clears.
- Existing documents contain historical status snapshots. In particular, `MASTER_CLOSURE_CHECKLIST.md` and `LAUNCH_GATE.md` include dated evidence. Refresh their live claims before relying on them as current production truth.
- The Launch Gate explicitly records unresolved live payment certification, a live auth matrix, and staff role/tenant self-escalation as a production blocker in its documented baseline. These require current re-verification; do not assume the old date is today's live state.

## Master delivery register

| ID | Programme | Workstream | Continuity / existing evidence | Current stage | Priority | Next closure action | Closure evidence |
|---|---|---|---|---|---|---|---|
| A1 | Trust & release | Master integration | PR #1164; latest source head `db95029b8b5f57a5b6a030f6035aca544a933157`. Parent `4eb62a8`: clean migration apply passed; chain verification 2/2; CI 16/17 (Playwright E2E cancelled); Python security/manifest tests, 153 unit-test files / 1,419 tests, type check, lint, build and schema drift passed. Three canonical manifests regenerated and selectively ported in `db95029`; current exact-head suite is queued/running. | Active; current-head verification pending | P0 | Confirm exact-head CI/E2E, schema/chain, launch security, Gitleaks, MobSF, ASAL-5 and acquisition evidence | All exact-head checks green; independent review; release proof; production controls |
| A2 | Trust & release | Ads Gate | Prior ADS-NETWORK-001 and CSP/consent evidence; Ads work is represented in current integration candidates | Implemented in part; not certified | P0 | Re-run gate against current source and current deployment; close live consent, withdrawal, attribution and reviewer evidence | Exact-SHA gate output plus independent browser/session and production evidence |
| A3 | Trust & release | Deployment / Vercel | Previous combined status at `3718d611` linked to Vercel Free/Hobby build-rate-limit page | Provider limit previously observed; current head not yet deployed | P0 | Retry Preview only after quota window clears; retain Free/Hobby; no alternate production lane or paid upgrade | Ready Preview URL, exact deployment SHA, artifact integrity and smoke tests |
| A4 | Trust & release | Authorization, RLS, tenant isolation | `link_entities` NULL-role fix `f2f6b63`; KPI NULL-role guard `8afc3f4`; subject-only regressions in Journey 8 and RPC guard suite; final-order staff row/auth-user immutability guard; transaction-scoped platform-admin fixture. Parent `4eb62a8` clean migration apply and chain verification passed. | Source corrections implemented; parent DB replay passed; exact-head `db95029` replay pending | P0 | Verify subject-only, anon, inactive-member, explicit service-role and immutable staff-id/user-id cases at `db95029`; inspect effective function body and ACLs | Exact-head PostgreSQL replay and both regression suites pass; independent review of function body/ACLs; production migration inventory and controlled non-customer validation |
| A5 | Trust & release | Staff identity and onboarding continuity | Final-order immutable staff-row/auth-user guard; scoped verified insert contexts for `create_business_and_owner` and `create_subsidiary`; `bootstrap_business` client execution revoked; `provision_sso_user` service_role-only; final-order `create_invite` restores normalized role/member kind, 1–30 day bounded expiry and multi-business disambiguation. Journey 8 cleanup now deletes channel-member fixtures before business teardown; parent `4eb62a8` migration apply passed. | Source implemented; parent DB replay passed; exact-head rerun pending | P0 | Re-run owner identity immutability, onboarding/subsidiary creation, invite normalization/expiry, SSO and legacy RPC ACL tests at `db95029` | Fresh DB replay; Journey 8 and service-role RPC tests pass; independent review of SECURITY DEFINER ownership, search_path and grants |
| A6 | Trust & release | Database and migration integrity | Generator now preserves prior protected classifications and fails closed on malformed prior manifests. Isolated regeneration validated 1,207 contract objects, no protected-object downgrade, valid JSON and exactly three changed artifacts; only `rpc-manifest.json`, `trigger-manifest.json` and `production_contract.json` were selectively ported in `db95029`. | Generated artifacts committed; exact-head manifest gate pending | P0 | Confirm generator output is clean/no-op at `db95029`; rerun migration/contract/schema gates; reconcile repo chain to production ledger without replay | Clean exact-head tests, no silent security downgrade, regenerated artifacts match generator, production migration inventory; no blind replay |
| A7 | Trust & release | Secrets, dependencies, security scans | ASAL-5 current-tree secret scan passed (611 files) and Semgrep passed 0 findings across 1,567 files / 412 rules on parent. Historical scanner now has an exact path-and-context exception for the fixed synthetic AWS test sample; same sample remains blocked in application-source paths. Prior Gitleaks scan reported 150 historical matches across 86 commits; not blanket-ignored and full history triage remains open. ASAL-5 at `4f58c46` was externally blocked only by Cloudflare Managed Challenge HTTP 403. | Scanner fixture correction implemented; current exact-head suite pending; live-origin probe externally blocked | P0 | Confirm exact-head historical scan, Gitleaks and TruffleHog; triage every historical finding for actual exposed credentials; obtain authorized origin inspection path | Full history triage with evidence; no unreviewed secrets; exact-head gates; independent validation |
| A8 | Trust & release | Android/mobile security baseline | MobSF parent scan reported minSdk API 24 (Android 7) as ERROR and generic client-side business-admin checks as WARNING. Added obscured-touch filtering in `MainActivity.java` and regression test `androidActivitySecurity.test.ts` (`d2f61bb`, `4f58c46`). Kept minSdk 24 unchanged pending product compatibility decision; API 29 would exclude Android 7–9 devices. | Tapjacking hardening implemented; exact-head Android/MobSF verification pending; minSdk policy unresolved | P1 | Verify touch filter in Android build/MobSF; validate backend authorization behind client-side role gates; decide whether security baseline outweighs older-device support | Android build + static scan; server-side authorization evidence; documented minSdk decision |
| B1 | Commercial engine | Pricing catalogue and packaging | Commercial Constitution defines `pricing_tiers` as runtime authority and lists five codes (starter/team/business/pro/scale); PR #1026 is architecture/spec work, not runtime implementation | Architecture documented; runtime completeness unverified | P0 | Trace Pricing UI → authoritative DB catalog → server quote resolver → checkout; reconcile founding price locks and NGN/USD catalog | Tests proving displayed quote equals server-authoritative amount; no client-set amount; catalog/entitlement consistency |
| B2 | Commercial engine | Checkout and payment settlement | #1164 exact head `dafb5441fa8870a7ad6045fdf574ed23e9084c30` now routes Paystack webhook/verify/reconcile/cron and Paddle webhook success through `settle_provider_payment`; Paddle identity checks and expected-vs-gross accounting are source-implemented; contract/runtime tests and entrypoint audit added. Exact-head CI `52706218683`: Schema Drift and Session Lifecycle passed; other jobs queued at latest poll. | Implemented / source-readback complete; exact-head runtime verification pending; not certified | P0 | Finish fresh migration apply, Edge type-check, runtime settlement suite, full CI; inspect provider signature/replay/failure/refund semantics and obtain independent payment review | Exact-head CI + database replay; Paystack/Paddle sandbox/replay/failure/refund evidence; ledger/subscription/entitlement/invoice invariants; independent review |
| B3 | Commercial engine | Subscription lifecycle | Existing subscription/entitlement architecture and commercial constitution | Partially implemented; lifecycle evidence incomplete | P0 | Exercise upgrade, downgrade, renewal, past-due, grace, cancellation, refund and recovery states | State-machine tests and customer-safe entitlement transitions |
| B4 | Commercial engine | Tax, currency and financial integrity | Constitution defines currency, minor units and tax principles; broad global-money audit remains | Needs scoped implementation audit | P1 | Separate Avenize subscription billing from customer business accounting; inventory FX/tax/rounding/chargebacks/payout reconciliation | Reconciled fixtures and jurisdiction-specific supported-scope statements |
| C1 | Customer activation | Signup, auth and recovery | Existing onboarding domain implementation; auth/invitation branches #939/#1099/#1198 | Active / needs end-to-end validation | P0 | Reconcile current auth/invitation changes; run fresh user, existing user, OAuth, recovery, refresh and logout journeys | Production-safe test accounts; durable business/staff membership; no re-onboarding loops |
| C2 | Customer activation | Workspace creation and first value | Canonical `create_business_and_owner` flow documented; historical onboarding implementation exists | Implemented in part; current journey unverified | P0 | Validate create business → owner membership → default workspace/channel → first record → meaningful workflow | Fresh-customer E2E with persistence after refresh/re-login |
| C3 | Customer activation | Import and migration concierge | Prior gap audit identifies safe CSV/Excel import/export as incomplete | Not established as complete | P1 | Inspect existing import surfaces; implement safe preview/mapping/dedupe/dry-run only where absent | Tenant-scoped import/export, error report, rollback and portability tests |
| D1 | Complete business OS | Feature upgrades and approval workflow | Feature PR #1203; AI Operations PR #1191; both previously open/draft | Active; integration pending | P1 | Reconcile feature branches with current module contracts and permissions | Role-based workflow tests; no dead-end UI; audit trail |
| D2 | Complete business OS | Core operational lifecycles | Existing CRM, finance, inventory, projects, staff, tasks and support modules; historical workflow gaps | Existing capability breadth; lifecycle completeness unverified | P0 | Select and test lead-to-cash, procure-to-pay/stock, employee lifecycle, project-to-profit and ticket-to-resolution | Complete lifecycle tests with persistence, permissions, reversals and reporting |
| D3 | Complete business OS | Customer Operations / SLA | Prior ticket fixes `760003f`, `c25026b`; SLA `b6288d5` | Previously implemented; current closure unverified | P1 | Verify ownership, SLA clock, escalation, customer visibility, reopen and resolution feedback | End-to-end ticket lifecycle and SLA timing evidence |
| D4 | Complete business OS | Reporting and operational truth | Existing intelligence/reporting surfaces; audit identifies role-aware reports and financial reconciliation as risks | Needs targeted validation | P1 | Trace each critical KPI to source records, currency, period, freshness, permission and drilldown | Reconciled totals and role/tenant export tests |
| E1 | Global experience | Rebranding and design system | Brand PR #1156; earlier logo and design-token work | Implemented in part; draft candidate | P1 | Reconcile #1156 with approved identity; scan public, authenticated, PWA and native surfaces | Visual regression, contrast/accessibility, asset consistency and exact-SHA build |
| E2 | Global experience | Mobile, accessibility and performance | Existing responsive/UX work; mobile production pass historically deferred | Existing foundations; production pass incomplete | P1 | Run route/device coverage, keyboard/screen-reader/reduced-motion and performance checks | Device/browser evidence and accessibility findings closed |
| E3 | Global experience | Localization and international readiness | Commercial constitution supports NGN/USD; historical docs describe 10 locales but limited route coverage | Source foundations exist; coverage unverified | P1 | Audit routes, emails, PDFs, dates, numbers, time zones, RTL, currencies and tax scope | Route/locale coverage matrix and locale regression tests |
| E4 | Global experience | Integrations and offline operations | Historical gap audit identifies connector health, offline drafts/conflicts and device validation | Needs discovery; not assume absent | P2 | Inventory supported connectors and critical offline workflows; prioritize actual demand | Connector health/retry/disconnect tests; offline conflict/replay tests where supported |
| F1 | Growth & customer success | SEO / AEO / GEO | PR #1178 contains broad content/page implementation | Implemented in part; checks and release incomplete | P1 | Resolve exact-head security/build/edge checks; render and audit all target pages | Technical SEO checks, rendered content audit, canonical/schema/sitemap validation |
| F2 | Growth & customer success | Analytics and attribution | GA marketing property collection confirmed by owner; code includes funnel attribution | Collection confirmed; quality/attribution unverified | P1 | Verify consent-aware event firing and landing → signup → activation → paid attribution | Event QA, deduplication, consent withdrawal and source-to-revenue reconciliation |
| F3 | Growth & customer success | Customer success, education and retention | Prior gap audit identifies health, renewal, churn, feedback and education loops | Partial / needs audit | P2 | Inventory existing CRM/support/analytics surfaces before adding workflows | Measured activation, retention, support outcomes and feedback loop |
| F4 | Growth & customer success | AI operating layer | AI Operations PR #1191 and existing deterministic intelligence architecture | Active / partial | P2 | Validate provenance, permission filtering, approval, audit, fallback and cost controls | Adversarial tests and evidence-linked outputs; consequential actions require approval |

## Immediate execution order

### Wave 0 — unblock the integration spine
1. Poll exact-head CI, migration-chain, schema-drift and ASAL-5 jobs; the observed Actions queue was 199 runs, so do not add redundant workflow triggers.
2. Inspect exact-head annotations and logs as soon as jobs execute; prioritize Python manifest tests and clean migration replay including the newly wired authorization suites.
3. Compare #1200 against #1164; determine whether it is a descendant, sibling or conflicting integration candidate before merging anything.
4. Classify each confirmed failure as source defect, stale/generated artifact, external runner/provider failure or test-contract defect.
5. Fix confirmed source defects in isolated commits and rerun targeted tests; regenerate manifests only after the preservation regressions pass.
6. Re-run required checks on one exact integration SHA; no production apply or release while any P0 evidence is outstanding.

### Wave 1 — close P0 customer and commercial journeys
1. Pricing catalogue and server-authoritative quote.
2. Checkout → provider → webhook → ledger → subscription → entitlement.
3. Fresh signup → workspace → first meaningful workflow.
4. Role/tenant isolation and staff role-escalation denial.
5. Lead-to-cash and support-to-resolution critical journeys.

### Wave 2 — release, experience and growth
1. Vercel Preview availability and release evidence.
2. Ads Gate live evidence.
3. SEO/AEO exact-head verification.
4. Brand system application-wide verification.
5. Analytics attribution and customer-success instrumentation.

### Wave 3 — broader completeness
Localization/tax coverage, data portability, integrations, offline workflows, native mobile, enterprise assurance and advanced industry packs. Do not claim these are launch blockers unless the target launch scope requires them.

## Daily evidence update format

For each ID, record:

- **Owner / branch / PR:**
- **Exact base SHA → head SHA:**
- **Implementation change:**
- **Tests run and results:**
- **Independent validation:**
- **Production evidence:**
- **Remaining blocker / dependency:**
- **Status transition and date:**

No status may advance based only on an implementation claim. If evidence is unavailable, say **not verified**.

## Historical source documents to reconcile

- `MASTER_CLOSURE_CHECKLIST.md` — historical closure record; refresh dated claims.
- `LAUNCH_GATE.md` — source/code/db/live distinction and known launch blockers; refresh production state.
- `docs/commercial/AVENIZE_COMMERCIAL_CONSTITUTION.md` — canonical commercial architecture; runtime must be tested against it.
- `docs/BUSINESS_OWNER_PRODUCT_GAP_AUDIT.md` — broad risk inventory, not current live status.
- `docs/intelligence/OPERATIONAL_TRUTH_RECOVERY_AUDIT.md` — scenario-based evidence recovery, dated baseline.

### P0 security remediation — follow-up at 2026-12-29 12:38 UTC

- Corrective candidate: [#1206](https://github.com/River-Ways/fabric/pull/1206), latest head `5b538f800536055432d6dc50eb54a2ba859180fd` (four commits; still draft).
- Independent source review confirmed the new migration is ordered after the existing `zzzzzzzzzz_link_entities_internal_callers.sql` migration and preserves the internal no-JWT path while requiring membership for every other non-empty claims object.
- Expanded Journey 8 beyond the original regression: it now directly tests graph writes for (1) empty-claims internal caller, (2) explicit service_role JWT, (3) authenticated member of the target business using a subject-only JWT, (4) anonymous JWT denial, and (5) authenticated non-member denial.
- Exact-head workflow runs: Schema Drift Check and CI are queued; Avenize Brand Constitution passed. No migration replay result is available yet. The prior queued workflow attempt was cancelled when the new test commit superseded its SHA; it is not counted as a pass or failure.
- Vercel Free/Hobby Preview for this exact SHA is building in project `fabric`: deployment `dpl_FBwfzcPAA9gtteBmgEgzcSU2mnYF`, preview `https://fabric-git-fix-link-entities-null-role-claim-guar-b578df-apped2.vercel.app`. Build logs show clone and dependency installation started; no ready state or smoke test yet.
- Status remains **implemented; verification pending**. No production migration, customer-data mutation, payment action or production deployment has occurred. Do not merge until migration replay, the full Journey 8 matrix, exact-head CI, effective function/ACL review and Preview smoke tests are complete.


### P0 validation update — 2026-12-29 12:39 UTC

- Vercel Preview deployment `dpl_FBwfzcPAA9gtteBmgEgzcSU2mnYF` reached **READY** for exact source SHA `5b538f800536055432d6dc50eb54a2ba859180fd`; GitHub's `Vercel – fabric` status is **success**.
- Preview HTTP smoke checks returned **200 OK** for `/`, `/login`, `/signup` and `/pricing`; these prove static hosting/SPA fallback only, not client-rendered browser flows or authenticated business journeys.
- Schema Drift Check workflow `52521987697` completed **success** on this exact SHA.
- The migration-test job in that workflow and the main CI workflow are still queued; no database replay or Journey 8 pass is yet established.
- Vercel build logs report `npm ci` audited 611 packages and found **36 vulnerabilities (14 moderate, 21 high, 1 critical)**. Build continued and completed. Treat this as a separate dependency-security blocker: obtain the full audit tree, map direct/transitive paths and patched versions, then update with lockfile-preserving targeted changes. Do not run `npm audit fix --force` blindly.
- Preview build also emitted non-fatal warnings: deprecated `glob@13.0.7`, deprecated `vercel@62.7.0`, unknown npm `cache-dir` config and undeclared-but-transitively-resolved `playwright-core`. These need classification; they did not block this Preview.


### P0 remediation follow-up — exact-head failures diagnosed and corrected (2026-12-29 13:10 UTC)

- Previous candidate `5b538f800536055432d6dc50eb54a2ba859180fd` did pass Migrations Apply Clean, Build, Playwright E2E, Type Check, Lint, Unit Tests, Schema Drift Check, and the principal design/UX gates. It did **not** pass all database/security gates.
- Dedicated migration replay had already passed Journey 8 on the corrected graph writer (log: `J8 caller authorization: internal(no-JWT) allowed, non-member refused`) but then failed in existing `tests/database/18_service_role_rpc_claim_guards.sql`: the test called `control_plane_set_riverways_admin`, whose backing `platform.riverways_admins` table is intentionally provisioned outside the public migration chain and is absent from the clean test database.
- Corrective test-only change: create a transaction-scoped fixture schema/table for `platform.riverways_admins` inside the test transaction. The test rolls back, so this does not create or alter a production roster.
- Contract-manifest failure was traced to the classifier missing explicit high-impact RPC names (approval/HR/automation and financial/subscription operations), causing security-sensitive entries to be downgraded. Added explicit names to `SECURITY_NAME_PATTERNS`; do not accept generated manifest changes until the diff is reviewed against all protected operations.
- Historical secret scanner suite had one negative-control mismatch: the test fixture's exact quoted Tesseract token line did not match the allowlist's comma/quote form. Added a path-specific exact-line exception; all other paths remain untrusted and scanned.
- These three corrections are on PR #1206 latest head `d18a262a7adff85d15425ce98606fd48d4fd4168`. Fresh exact-head GitHub checks were queued at 13:08 UTC; no new pass is yet claimed.
- Vercel's status for this new SHA is failed with `upgradeToPro=build-rate-limit`. The previous SHA's Preview remains evidence of a successful build, but new Preview builds are currently blocked by the Vercel build-rate limit. Do not upgrade to a paid plan; continue GitHub-hosted verification and use the previous Preview only for static route smoke evidence.
- Release state remains **blocked / verification pending**. No merge, production migration, production deployment, or customer-data operation.


**Register owner:** Avenize master integration workstream.  
**Next update trigger:** Every material PR integration, exact-head check result, production verification or blocker change.


## 2026-12-29 exact-head CI findings — integration SHA `285baa304874f74de90a18d2432247dea0716846`

The following results were read from GitHub Actions job records/logs for this exact integration SHA:

| Check area | Observed result | Correct interpretation / action |
|---|---|---|
| Typecheck | PASS | Source typecheck completed. |
| Lint | PASS | Source lint completed. |
| Build | PASS | Production build completed in the verification job. |
| Unit tests | PASS — 152 files, 1,412 tests | Strong source-level evidence; does not replace database or browser journeys. |
| Operationalization verify | FAIL after the above passed | Workflow applied safe codemods and regenerated three tracked artifacts, then failed because CI does not commit contributor changes. Diff: `rpc-manifest.json`, `trigger-manifest.json`, `production_contract.json`. Review generated diffs before committing; do not blindly accept security-sensitivity reclassification changes. |
| Contract-manifest | FAIL | Generated contract artifacts differ from committed snapshots. Regenerate, review and commit only verified generated output. |
| Migration replay | FAIL | Migration application, schema queryability, RLS attack suite, money-table write lockdown, payment E2E contract and several guards passed; the cross-module journey matrix failed at Journey 8. |
| Journey 8 | **FAIL — P0** | `non-member browser caller wrote to another tenant's graph`. This is a security-boundary regression, not a flaky UI test. Do not merge or release until explained and fixed. |
| CodeQL | FAIL — 5 new alerts reported (4 high, 1 medium) | Review alert locations and dataflow; do not dismiss based on broad PR size. |
| MobSFscan source | FAIL | Report includes Android min API 24 (ERROR) and JavaScript client-side role/entitlement gates (WARNING). Distinguish native packaging policy from actual server-side authorization; client gates cannot be the security boundary. |
| Launch security audit | FAIL | Historical secret-pattern matches were reported, while current-tree hits were none; RLS and strict input-validation controls were WARN. Fix scanner precision only with tests and retain genuine history findings. |
| Gitleaks | Exact job outcome must be checked separately | Do not infer a leak from the launch-audit historical-pattern result; inspect the dedicated scan artifact and findings. |
| Cloudflare Workers build checks | FAIL | Provider-side builds failed for `fabric` and `avenize`; obtain build logs before classifying as source or provider configuration failure. |

**Important generated-artifact caution:** The operationalization patch changes multiple `security_sensitive` classifications in the RPC/production contract manifests. Some appear to demote privileged or consequential functions. These classifications are governance metadata and must be individually reviewed against function behavior and grants before any generated patch is accepted.

**Immediate P0 remediation owner:** master integration lane.  
**Do not:** bypass Journey 8, weaken the guard, alter the test to accept cross-business writes, or apply migrations to production to investigate this CI failure.


### P0 security remediation — PR #1206

- Corrective candidate: [#1206](https://github.com/River-Ways/fabric/pull/1206), head `d18a262a7adff85d15425ce98606fd48d4fd4168`.
- Root cause: SQL three-valued logic. The absent JWT role claim produced NULL; `NOT NULL` remained NULL, and the PL/pgSQL IF skipped the membership guard.
- Fix: later append-only migration explicitly coalesces the role comparison to FALSE. The no-role-claim JWT case is retained as the regression test.
- Current validation: As of 2026-12-29 13:13 UTC, GitHub Actions Schema Drift Check, Brand Constitution and CI runs remain queued on exact head `d18a262a7adff85d15425ce98606fd48d4fd4168`; all 23 associated jobs inspected are still queued, with no job steps/logs available yet. This is an execution/runner bottleneck, not a passing result. Cloudflare Workers build checks for `fabric` and `avenize` have reported failure/skip on this branch; provider build logs remain separate evidence.
- Status remains **implemented in draft PR; verification pending**. Do not mark closed until Journey 8 and exact-head checks pass.


## 2026-12-29 continuation update — exact head `d18a262a7adff85d15425ce98606fd48d4fd4168`

- PR #1206 remains open, draft, and unmerged. Its head is `d18a262a7adff85d15425ce98606fd48d4fd4168`; base remains integration SHA `285baa304874f74de90a18d2432247dea0716846`.
- Re-read the PR metadata and patch: the append-only `link_entities` migration uses `COALESCE(v_claims->>'role' = 'service_role', false)`, preserves empty-claims internal callers and explicit service-role callers, and checks target-business membership for all other non-empty JWTs. Journey 8 includes subject-only member, subject-only non-member, anonymous and service-role cases. This is source review only, not execution proof.
- The test-18 fixture adds `platform.riverways_admins` inside the test transaction so clean migration replay does not depend on an externally provisioned control-plane table. Exact-head migration-test remains unverified until the workflow executes.
- Latest exact-head workflow state at 13:13 UTC: Brand Constitution, CI and Schema Drift Check are all `queued`; all 23 jobs across these runs are `queued`. No logs or step results are available. Recheck runner availability; do not infer success from queued jobs.
- Vercel deployment bots reported `api-deployments-free-per-day` (>100 deployments/day) for both `fabric-live` and `fabric` at 12:32 UTC. Do not upgrade or spend; wait for quota reset and use the previous ready Preview only as static smoke evidence. Cloudflare preview reported `Skipped` / `Not deployed`, not a deployment success.
- No production migration, production deployment, merge, customer-data change or payment operation performed.
- Next actions: restore/await CI execution; inspect exact-head migration-test, Python security/manifest and contract-manifest outcomes; review every generated security-sensitivity downgrade before accepting artifacts; then rerun required checks and independently inspect effective function definition/ACLs.

**Status:** PR #1206 implemented in draft; exact-head verification blocked by queued GitHub jobs and provider deployment quotas. P0 tenant-isolation blocker remains open.


## 2026-12-29 verification and corrective follow-up — PR #1206

- Corrective PR #1206 advanced to exact head `5a4dbd3f14d1db197e0d7aaceb3b018d2b6cce49` on branch `fix/link-entities-null-role-claim-20261229`. It remains draft and unmerged.
- Exact prior-head `d18a262a7adff85d15425ce98606fd48d4fd4168` migration-test **PASSED**. Full migration replay completed; Journey 8 emitted `PASS: all cross-module journeys satisfied` and `J8 caller authorization: internal(no-JWT) allowed, non-member refused`. The suite also passed the transaction-scoped service-role RPC claim guard fixture. This is CI test-database evidence, not production verification.
- On that same exact prior head, Migrations Apply Clean, Schema Drift Check and Unit Tests passed; CI typecheck, lint, edge-function typecheck, session lifecycle, agent harness, UI contract, design/UX and localization gates passed. UX Gate was still running at last poll.
- Two failures were isolated: (1) Python security suite failed only `test_remaining_historical_negative_controls_are_scoped` because the reviewed WASM fixture was supplied as bounded context but the scanner sliced it using an unrelated repository line number; (2) contract-manifest diff contained 37 security-sensitivity downgrades, including risk scoring, approval/configuration, automation, notification, platform payload sanitization, account deletion and support-state operations.
- Corrective follow-up committed to PR branch: `ece89e58527c0c8aad046d7c893a8e9cdeb4adc1` changes the WASM fixture exception to inspect the supplied bounded context directly, retaining exact path/line-prefix and WASM/base64 checks. `5a4dbd3f14d1db197e0d7aaceb3b018d2b6cce49` expands the contract classifier to retain sensitive classification for consequential risk, approval, automation, notification, payload-sanitization, account-deletion and support operations. This avoids accepting broad generated downgrades without review.
- Fresh exact-head CI run `52530021138`, Schema Drift Check run `52530021074`, and Brand Constitution run `52530021078` were created for `5a4dbd3f14d1db197e0d7aaceb3b018d2b6cce49`. At the last poll all 23 jobs were queued; no new-head pass is claimed yet.
- A separate experimental branch was created during branch-name reconciliation; it is not the PR head and is not part of the release candidate. Preserve it; do not merge it. The PR head above is authoritative.
- No production data, production migrations, payments, DNS or deployment changed. Vercel Free/Hobby quota remains a deployment constraint; do not upgrade.

**Current status:** The critical Journey 8 security regression is fixed and has passed full CI migration replay on the previous candidate SHA. Two test/governance failures have targeted source corrections on the current PR head; their rerun is pending. P0 remains open until exact-current-head CI, independent ACL/function review and controlled release evidence are complete.



## 2026-12-29 exact-head recheck — PR #1206

- Authoritative PR head is `5a4dbd3f14d1db197e0d7aaceb3b018d2b6cce49` on branch `fix/link-entities-null-role-claim-guard-20261229` (the `-guard` suffix is part of the actual PR branch). PR remains open, draft, unmerged, based on integration SHA `285baa304874f74de90a18d2432247dea0716846`.
- Brand Constitution run `52530021078` completed **success**; its sole job passed.
- CI run `52530021138` and Schema Drift Check run `52530021074` remain **queued** at this recheck. All 15 CI jobs and all 7 schema-drift jobs are queued; no steps/logs are available. In particular Python Security and Manifest Tests job `162520841793`, contract-manifest job `162520772483`, and migration-test job `162520772690` have not executed. Do not count these as passes.
- Source re-review confirms the bounded-WASM-context scanner correction is constrained to the exact documented historical-report line shape and requires both `base64` and `wasm` in the supplied context. The Tesseract exception remains confined to `scripts/security_launch_audit.py` and exact fixture text. The contract classifier explicitly protects the reviewed high-impact approval, HR, automation, notification, platform-payload, account-deletion and support operations; remaining generated classifications still require CI diff review.
- Migration source review confirms the appended `link_entities` replacement coalesces a missing role claim to false, preserves empty-claims internal and explicit service-role callers, checks target-business membership for other non-empty claims, and verifies effective anon/authenticated/service-role privileges inside the migration. This is source review, not executed ACL proof.
- The PR description has been refreshed to identify the actual branch/head and current evidence state. No merge, production migration, payment, DNS change, paid-plan upgrade or production deployment occurred.
- **Status:** implemented in draft; exact-head verification is currently blocked by queued GitHub runners. P0 remains open.

**Next:** poll the same run IDs; inspect Python/manifest and migration-test results first; review every generated security-sensitive classification change; then independently validate the effective function definition and ACLs on the isolated migration database.

---

## Harmonized readiness architecture — 2026-12-29

The six programmes and their A1–F4 workstream IDs above remain the detailed implementation register. The following eight readiness domains are the consolidated assessment view; they do **not** create parallel projects or replace existing IDs.

| Unified domain | Existing register mapping | Acceptance outcome | Sequence |
|---|---|---|---|
| 1. Security and data integrity | A4–A6; relevant B/C/D identity and permission checks | Tenant boundaries, platform-admin separation, RLS/RPC/storage grants, migration integrity and security scans independently pass | P0 |
| 2. Platform and release integrity | A1–A3; A2 Ads Gate; CI, Vercel, provenance, monitoring | One exact source SHA passes required checks, is preview-validated and has traceable release/rollback evidence | P0 |
| 3. Identity and financial operations | B1–B4; C1; relevant A4 authorization | Signup/recovery, server-authoritative pricing, provider settlement, ledger, subscription and entitlement journeys pass | P0 |
| 4. Product and business-process integrity | C2–C3; D1–D4 | Fresh business reaches first value; core operational lifecycles persist, reconcile, authorize, reverse and report correctly | P0/P1 |
| 5. Customer experience and service operations | A7; D3; E1–E2; C3 | Mobile/accessibility, notifications, support, import/export, backup and recovery meet tested acceptance criteria | P1 |
| 6. Legal, privacy and trust | A4–A7; B4; relevant C/D controls | River Ways Enterprise legal identity, customer terms, privacy, retention/deletion, audit and incident obligations match actual practice | P1 |
| 7. Commercial and acquisition readiness | B1–B3; F1–F3 | Positioning, pricing, website, discovery, funnel attribution, customer validation and retention are measured with real evidence | P1 |
| 8. Scale and international readiness | B4; E3–E4; F4; performance/cost work | Performance, regional coverage, localisation, integrations and operating cost are validated against an explicit target market and volume | P2 |

### Unified execution sequence

1. **P0 trust spine:** integrate safely; close tenant/privilege defects; reconcile migrations and generated contracts; verify secrets/dependencies; establish the authoritative deployment lane.
2. **P0 customer and money paths:** authenticate; create a business and owner membership; prove first value; reconcile pricing → checkout → provider → ledger → subscription → entitlement.
3. **P0/P1 complete business operations:** certify lead-to-cash, procure-to-pay/stock, employee lifecycle, project-to-profit and support-to-resolution journeys.
4. **P1 customer operations and trust:** accessibility/mobile, communications, support, backup/restore, privacy/legal and data portability.
5. **P1 commercial validation:** SEO/AEO, consent-aware analytics, pricing validation, controlled pilots, activation and retention evidence.
6. **P2 expansion:** performance/load, international scope, integrations/offline capabilities and cost sustainability.

### Current evidence refresh — 2026-12-29

- PR #1206 current corrective branch received commit `781bb386d8bcb6961a6a34373443e5fd3a262b05`. The change removes `action_authority_rung_rank` from the broad security-name pattern because it is a pure authority-ranking helper, not an authorization decision. Existing Python and Vitest regression tests explicitly require this helper to remain non-sensitive while retaining checks for actual authorization functions.
- Before that correction, the exact prior head's Schema Drift migration replay passed, but contract-manifest verification failed because generated artifacts were stale. CI's Python security/manifest suite and Vitest each exposed the same over-classification defect. The source correction is committed; rerun on the new exact head is required.
- The prior exact-head CI had typecheck, lint, schema drift, migration replay, edge-function typecheck, session lifecycle and several design/UX gates pass; Unit Tests and Python Security/Manifest Tests failed on the helper classification; UX Gate was still running. Do not treat the overall CI as green.
- Generated contract diffs also changed object-definition provenance and several security/repair classifications. Regenerate and review the complete artifact diff; do not accept broad classification changes without checking each consequential RPC and trigger.
- PR #1205 remains the documentation integration point; PR #1206 remains a separate draft security fix. Neither is merged or certified. No production migration, production release, live payment, customer-data mutation, DNS change or paid-plan upgrade has been performed.

The eight domains are reporting lenses only. Work items, branches, PRs, evidence and closure remain attached to the existing A1–F4 IDs so ownership and history are preserved.

---

## Exact-head reconciliation update — 2026-12-29 (continued)

### Current exact-head and branch reconciliation

| PR | Current head / branch | Comparison to current integration branch | Observed state | Required action |
|---|---|---|---|---|
| #1164 | `285baa304874f74de90a18d2432247dea0716846` | Integration baseline | Open draft; earlier CI had material failures | Keep as integration spine; do not certify until exact-head required checks pass |
| #1205 | `1164b8bace6f028d1d2221bbbf11eade2bcebf2b` | 11 commits ahead, 0 behind at comparison | Open draft; CI and Brand Constitution queued | Keep documentation-only; rerun checks after queue clears |
| #1206 | `781bb386d8bcb6961a6a34373443e5fd3a262b05` | 9 commits ahead, 0 behind at comparison | Open draft; CI, Brand Constitution and Schema Drift queued | Verify exact head; independently test subject-only JWT member and non-member, anonymous, explicit service-role and empty-claims internal paths |
| #1200 | `d59493927fbe19c2f591f33e09494d203acea0c0` | 178 commits ahead, 0 behind at comparison | Open draft; nine workflow runs queued/pending; 62 changed files | Review as a broad operationalization/payment candidate; isolate payment settlement, reconcile workflow and manifest changes before integration |
| #1203 | `27964d16813bfcfe4ffd562ff1643a2c9443b384` | 94 commits ahead, 0 behind at comparison | Open draft; CI, Schema Drift, Brand Constitution, launch performance and preview runs queued | Review approval RPC, tenant authorization, concurrency tests and shared generated artifacts against the current integration head |
| #1198 | `e616ecf51e37fc8b0be12eace336848daaf062d6` | 33 ahead, 54 behind; diverged | Open draft; GitHub reports not mergeable | Preserve as evidence; rebase/port only after staff-invite transaction proof is reviewed against current migration order |
| #1188 | `e5bff19f2d201cb2571899afd9893031e50febf3` | 3 ahead, 71 behind; diverged | Open draft; generated contract/manifests | Do not merge stale generated artifacts; regenerate on the chosen integration SHA and review deterministic diff |
| #1177 | `e2318ec0034a512ca504cbaa28c959a31237c32e` | 7 ahead, 101 behind; diverged | Open draft; alternate per-function classifier implementation | Do not merge as-is. The integration baseline already contains a function-scoped SECURITY DEFINER / exact privilege classification implementation; compare behavior and tests, then retain one canonical implementation |

### Findings from source review

- The #1206 SQL correction is narrowly scoped to the final `public.link_entities` writer. Its key change treats a missing JWT role as false, so a subject-only JWT cannot bypass the active-staff membership check through SQL three-valued logic. The migration also checks effective anon execution privilege and required authenticated/service-role grants. Static review is not runtime proof; exact-head migration and adversarial tests remain required.
- The #1206 generator already contains function-scoped security classification on the integration baseline. PR #1177 is an overlapping alternative, not an independent fix to merge wholesale. Keep the integration implementation unless comparative tests show a specific missing case.
- The #1200 payment candidate introduces a service-role-only settlement RPC, ledger-row locking, provider amount/currency checks, underpayment rejection, subscription and entitlement synchronization, invoice balance updates, accounting rows and webhook outcome recording. Paystack/Paddle handlers call that RPC after provider verification. SQL contract/runtime tests exist, but no test result, live provider transaction or production settlement certification is established by source inspection.
- The #1200 and #1203 branches carry substantial shared changes (workflow definitions, contract manifests, migration tests and cross-module journey tests). Their commit counts and file overlap make blind merge/cherry-pick unsafe. Integrate one controlled candidate at a time and regenerate shared artifacts on the final exact SHA.
- #1198 is explicitly diverged from the current integration baseline and not mergeable. Preserve its staff-invite transaction proof; do not treat it as current integration evidence.
- #1188 generated manifests are behind the integration baseline. Do not merge its snapshot. Regenerate from the canonical migrations on the chosen candidate.
- At the time of refresh, the #1205, #1206, #1200 and #1203 workflow runs were queued or pending. Queued is not pass. The previous #1206 candidate's migration replay passed, while its Python contract-manifest and Vitest classification tests failed; the generator correction on the newer head still awaits execution.
- Vercel bot reported the Free/Hobby daily deployment cap for both `fabric` and `fabric-live` on #1206. One later Vercel bot comment reported a Ready Preview for that branch, but its comment does not prove the latest exact head, authenticated journeys, database connectivity or production behavior. Cloudflare PR preview was skipped. Do not trigger repeated deployment attempts or upgrade the plan to work around the cap.

### Next ordered execution actions

1. **Wait for and collect exact-head CI evidence** for #1206 and #1205; inspect failed job logs, not only check summaries.
2. **Choose the integration candidate SHA** after checking #1206's tenant guard and the base's staff-invite proof. Do not mix divergent branches.
3. **Port and verify atomic provider settlement** from #1200 onto that chosen SHA with its SQL contract/runtime tests and edge-function checks; reconcile webhook retry, duplicate delivery, delayed payment and underpayment behavior.
4. **Port and verify atomic approval decisions** from #1203 only after #1200/shared migration ordering is settled; preserve tenant-scoped actor resolution and concurrency proof.
5. **Regenerate the production contract, RPC, trigger and policy manifests** from the final candidate; review security-sensitive/repairable classification changes object by object.
6. **Rerun all required checks on one exact integration SHA** and obtain independent security review. Only then return to the Vercel Preview/human-session path when the free quota allows.

No PR was merged, no production migration or ACL change was applied, no real provider transaction was initiated, and no deployment or paid-plan upgrade was triggered by this refresh.



## 2026-12-29 follow-up source comparison

- Compared the complete replacement `public.link_entities` body against the immediately preceding final-order definition in `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_link_entities_and_assert_access_claim_boundary.sql`. The only executable body change is the intended NULL-safe service-role discriminator; signature, SECURITY DEFINER/search_path, membership branch, insert/upsert behavior and metadata/confidence semantics are preserved.
- Confirmed the new migration's `zzzz...` filename follows the repository's established append-only migration naming convention; it is not an isolated malformed filename.
- Re-polled exact-head workflow runs `52530021138` and `52530021074`: all 22 associated jobs remain queued. Brand Constitution `52530021078` remains passed. No exact-head test conclusion is available.
- **No source code change made in this follow-up.** Do not invent a code fix while the actual blocker is unavailable CI execution. Keep PR #1206 draft/unmerged pending the exact-head checks and independent runtime ACL evidence.

---

## Live branch heads — final refresh 2026-12-29

- Master register PR #1205 current head: `98a20c94dd33e1a0711346869f8d195dc4e0f566`; CI and Brand Constitution queued.
- Security PR #1206 current head remains: `781bb386d8bcb6961a6a34373443e5fd3a262b05`; CI, Brand Constitution and Schema Drift queued. The PR description's older candidate SHA is superseded by the exact-head comment added to the PR conversation.
- Payment PR #1200 advanced during this review to `fc04383448ceb934f9bfc98ef931536c47f4b8e5`. Fresh compare: 180 commits ahead of current integration, 0 behind; changed paths span workflow orchestration, production probes, generated contracts, River Ways MFA bridge, Paystack/Paddle handlers, payment migrations and runtime tests. CI and security/acquisition/performance checks are queued or pending. Review remains broad and must be decomposed before integration.
- Approval PR #1203 advanced during this review to `4864a5543444c7942f3ed38e7374902a79f46ea5`. Fresh compare: 95 commits ahead, 0 behind; 22 changed paths include shared CI, event bus, contract manifests, approval UI/RPC/migrations and concurrency tests. CI and schema/brand/performance/preview checks are queued. Review remains pending.
- Staff-invite PR #1198 remains `e616ecf51e37fc8b0be12eace336848daaf062d6`, 34 ahead / 54 behind and diverged on the latest compare. Do not merge it directly.
- Manifest PR #1188 remains `e5bff19f2d201cb2571899afd9893031e50febf3`, 3 ahead / 71 behind and diverged. Regenerate manifests on the selected integration candidate instead.
- Classifier PR #1177 remains `e2318ec0034a512ca504cbaa28c959a31237c32e`, 7 ahead / 101 behind and diverged. The current integration baseline already includes the function-scoped classifier family; do not merge the alternate implementation without a specific uncovered regression.
- The check-run refresh found #1205's earlier workflow attempt had some jobs cancelled while others remained queued; a new run is queued on its current head. #1206 and #1200/#1203 still have queued jobs and no new pass/fail evidence in this refresh. A cancelled or queued check is not a pass.

**Decision:** retain #1164 as the integration spine; keep #1205 as the single documentation/register PR; keep #1206 as the isolated P0 authorization correction; treat #1200 and #1203 as source branches for carefully porting payment and approval work after exact-head checks. Do not merge #1198, #1188 or #1177 as-is. Next implementation step is to establish clean exact-head evidence, then port one customer-critical transaction boundary at a time.


## Exact-head CI diagnosis — 2026-12-29 (13:5x UTC)

### PR #1206 — authorization guard

- Exact head: 781bb386d8bcb6961a6a34373443e5fd3a262b05 (unchanged during this diagnosis).
- Workflow run 52532420126 completed with overall Schema Drift Check conclusion failure, but the individual migration-test and schema-drift jobs both passed. The failing job was contract-manifest (162529022626), not SQL migration replay or schema-drift validation. Brand Constitution passed; main CI remains queued.
- The failing job ran scripts/generate_contract_manifest.py and scripts/generate_supabase_manifests.py. Generation completed and reported 1,207 contract objects (544 tables, 6 views, 647 functions, 10 buckets, 36 edge functions); frontend references resolved. It then detected generated artifacts that were not committed and exited with: Contract artifacts are stale. Run the contract and Supabase manifest generators, review the output, and commit the artifacts.
- Generated output reported changes to rpc-manifest.json and trigger-manifest.json, with schema, policy, index and edge-function manifests unchanged. The generated artifact bundle was preserved as workflow artifact 18149427553 for review. The generator log also shows security/repair classification and migration-provenance changes in the production contract. Those changes must be reviewed object-by-object before committing; do not blindly accept generated classifications.
- The previous status statement that Schema Drift Check was simply failed is too broad: SQL migration replay and schema-drift subjobs passed; the aggregate failed because the contract-manifest subjob found uncommitted generated outputs.

### Other exact heads and current queue

- PR #1205 register branch head: a36fb88f63870e75b277ab8e569e7c3af35ea6c5; Brand Constitution passed; CI queued.
- PR #1164 integration spine head: 7084aaa5b8297f549c6fae87afef2e10d0903a7a; its current broad gate set remains queued/pending.
- PR #1200 payment source branch head: fc04383448ceb934f9bfc98ef931536c47f4b8e5; Chain Verification and Cloudflare PR Preview passed, Brand Constitution passed, ASAL-5 failed, and Schema Drift/CI plus launch security/performance work remain queued or in progress. No settlement certification.
- PR #1203 approval branch head: 2d8ad19b3e0feb28962cc80e8b2425eff5ca9140; its Schema Drift, Brand Constitution, performance, preview and CI checks are queued. No approval-flow certification.

### Decision and next actions

1. Preserve the generated artifact bundle and inspect the full production-contract/RPC/trigger diffs, especially security-sensitive and repairable classification changes and defined_in provenance.
2. Commit generated artifacts only after deterministic review confirms that classifications and provenance are correct; rerun contract-manifest on the resulting exact head.
3. Continue #1206's SQL authorization review and exact-head adversarial tests. Passing migration replay does not prove runtime grants or tenant authorization.
4. Keep #1206 and #1205 open/draft. Do not merge, deploy, run live payments, apply production migrations, or alter production ACLs on this evidence.


## Authorization regression expansion — 2026-12-29

- PR #1206 advanced to exact head fc2e640dcff5763f306275c623dd627eaef2827d. Added a behavioral regression in tests/database/16_cross_module_journeys.sql: a staff row with active=false and a subject-only JWT must not write a relationship edge. The fixture restores active=true after the probe. This extends coverage beyond the existing active-member, cross-tenant non-member, anonymous JWT, explicit service_role JWT and empty-claims internal-caller cases.
- The prior exact-head run 52532420126 still describes only SHA 781bb386d8bcb6961a6a34373443e5fd3a262b05. It is stale for the new head. The new head currently has no workflow-run record returned yet; do not transfer prior pass/fail results to it. Await fresh exact-head checks.
- PR #1205 register branch advanced to d52e9aeb853d9004ae808ce26500fcc33865111f. Its new CI and Brand Constitution runs (52535461460 and 52535461552) are queued.
- Next: obtain fresh #1206 checks, inspect generated contract artifact classifications and trigger inventory before any artifact commit, then address the contract-manifest stale-artifact gate without weakening it.

- Register PR #1205 subsequently advanced to exact head c92407f21223fbe153780b7f90c3ba1a5c36aefa when this authorization update was recorded. No workflow-run records were returned for that newest head yet; the previously queued runs belonged to the immediately preceding SHA and are not transferable.


### 2026-12-29 — exact-head CI follow-up (PR #1206)

- Candidate at start of this check: `5a4dbd3f14d1db197e0d7aaceb3b018d2b6cce49`.
- Migration replay passed (job `162520772690`); schema-drift, pricing-constitution, shadowed-columns, dead-ui and design-constitution checks passed. Brand Constitution passed.
- CI passed: Type Check, Design Constitution, Anti-Slop Release Gate, Schema Drift Check, Lint, Localization Catalog Gate, Agent Harness, UX Gate, UI/UX Constitution, UI Contract, Migrations Apply Clean, Edge Functions Type Check, Session Lifecycle Contract.
- CI failed: Unit Tests (job `162520841316`), Python Security and Manifest Tests (job `162520841793`), and contract-manifest (job `162520772483`). Playwright and Build were skipped.
- Root cause isolated in the two test failures: `action_authority_rung_rank` was explicitly added to the security-sensitive name allowlist even though the existing regression tests require this pure ranking helper to remain non-sensitive. Removed only that explicit name token in follow-up commit `fc593774a9ca15bfb18bb77955e8fd998f6bbfe1`; no broader classifier rule or test was weakened.
- Contract-manifest remains unverified pending a rerun and review of the generated artifact diff. No bulk regeneration or security downgrade was accepted.
- PR #1206 remains draft and unmerged. No production database, customer data, payments, DNS, secrets, or deployment were changed.


## Follow-up exact-head security test correction — 2026-12-29 (14:xx UTC)

- PR #1206 exact head: c65093ba7238ac4e1935dc9b37fb8bbc19f9e561.
- The previous exact-head Schema Drift Check (run 52535770633, SHA fc2e640dcff5763f306275c623dd627eaef2827d) showed: schema-drift, design-constitution, shadowed-columns, dead-ui and pricing-constitution passed; migration-test and contract-manifest failed.
- Root cause for migration-test: tests/database/16_cross_module_journeys.sql now toggles a staff fixture's active flag, invoking the audit trigger, but the synthetic actor UUID was not seeded in auth.users. PostgreSQL rejected the audit row on audit_logs_user_id_fkey. The test now inserts the actor into auth.users before creating the staff fixture and catches only SQLSTATE 42501 for the expected inactive-member denial. Audit constraints/triggers remain intact.
- The contract-manifest failure is not merely stale generated outputs. The generator's current exact-function classification changes many existing function security/repair flags; examples include `transition_operational_intelligence_case` becoming security-sensitive (because its own definition is SECURITY DEFINER) and `update_daily_activity` becoming repairable/non-sensitive (because its definition is not SECURITY DEFINER and no exact privilege/search_path hardening was found). These are potentially valid corrections but require a reviewed object-level diff. The same output correctly detects the new guard_staff_identity_scope trigger and updates defined_in for user_in_business/user_is_admin to the latest hardening migration. Do not commit the generated production contract until the full classification delta is reviewed against function definitions and grants.
- New #1206 head has Brand Constitution, Schema Drift Check and CI runs queued (52536960486, 52536960610, 52536960512). These checks are for c65093ba7238ac4e1935dc9b37fb8bbc19f9e561; no new result is claimed yet.
- PR #1205 latest register head: 5bc2ecb40e060a9dd813de48a9b4084ab824ea01; CI and Brand Constitution are queued (52537013785, 52537013665).
- PR #1206 remains draft/unmerged. No production migration, customer data mutation, ACL change or release performed.

- Follow-on exact head for #1206: a6c6f5eec07323ac16c27c2a1636f874c210db8f. The inactive-member assertion's diagnostic string was normalized to a single escaped newline; this is formatting-only. No workflow-run record had appeared for this exact SHA at the time of this register update. Prior queued/failing runs remain tied to older SHAs.

- CI dispatch subsequently appeared for #1206 exact head a6c6f5eec07323ac16c27c2a1636f874c210db8f: Schema Drift Check run 52537225670, CI run 52537225657 and Brand Constitution run 52537225509. At refresh, all Schema Drift subjobs (including migration-test and contract-manifest) were queued; no fresh pass/fail result yet. PR #1164 latest head 8fb7821164110aa67e0dbbca527a9b4f090749bc also has its broad gate suite queued. The queue is system capacity/pending work, not evidence of pass or failure.

## Master control-point refresh — 2026-12-29 14:06 UTC

**Current integration source:** PR #1164, branch integration/avenize-master-workstream-20261228, head 8fb7821164110aa67e0dbbca527a9b4f090749bc. PR remains draft. This refresh supersedes the older 285baa baseline for current implementation status; historical check results remain tied to their original SHAs.

### New implementation and fixes
- Ads Readiness runner-target parsing was hardened for scalar, flow-sequence and block-sequence YAML, quoted labels, inline comments and exact case-insensitive membership. Local targeted smoke test previously passed 9/9; repository Vitest execution remains pending.
- Historical-secret scanner test fixtures were changed to construct synthetic credential examples from fragments (3fbb929d, ce6f0a45). Current-file readback shows no contiguous AWS/GitHub/Stripe token-pattern matches. Python test suite and full-history scan must rerun.
- Contract generation now preserves previously reviewed security_sensitive=true or repairable=false classifications and fails closed if the existing contract cannot be parsed (1ad25c64). Regression coverage added (f2bdcce6). Generated manifests are not to be accepted until exact-head regeneration is reviewed; do not silently downgrade security controls.

### Exact-head evidence and blockers
- On prior candidate 0f8cbb86, fresh PostgreSQL migration replay and included RLS/security suites passed. This includes cross-module journey tests, public booking lockdown, money-table write lockdown, payment E2E closeout contract, own-account security-event isolation, trigger field resolution, checkout rate-limit trigger and canonical notification route. These results do not certify later heads.
- On that same prior candidate, Typecheck, lint, build and unit tests passed (153 files / 1,419 tests). Operationalization failed only at the uncommitted generated-artifact guard after exposing RPC/trigger/contract drift. The attached diff showed security-classification downgrades; generator preservation is now implemented but not yet re-run.
- ASAL-5 static gate, typecheck, lint, seven ASAL contract tests and production dependency audit passed (zero production dependency vulnerabilities). Live production security probing returned BLOCKED because Cloudflare Managed Challenge returned HTTP 403 for avenize.com/, avenize.com/security, and app.avenize.com/app. This is not a pass and must not be bypassed.
- Acquisition readiness returned 11 PASS, 3 BLOCKED and 6 NOTE, decision NO-GO: EXTERNAL EVIDENCE REQUIRED. Blockers: live Cloudflare HTTP verification, real production payment lifecycle/revenue attribution, and exact-head CI success.
- Current integration head 8fb7821164110aa67e0dbbca527a9b4f090749bc has a complete workflow suite created, but jobs remained queued at the last poll. No current-head CI result is claimed. Vercel status still fails on Free/Hobby deployment quota; no paid upgrade is authorized.

### Cross-branch reconciliation
- PR #1206 (null-role link_entities authorization bypass) and PR #1200 (atomic Paystack/Paddle settlement) remain separate open/draft candidates. #1206 was 13 commits ahead / 17 behind the current integration branch at last comparison, with merge base 285baa304874f74de90a18d2432247dea0716846. #1200 is also based on an older integration SHA. Preserve both; reconcile their source changes deliberately onto current integration rather than wholesale merging either branch.
- PR #1164 is the active integration candidate. PR #1205 is this portfolio register. No merge, production migration, customer-data mutation, live payment, DNS/secret change, production cutover or paid-plan upgrade was performed.

### Reordered next actions
1. **P0 — tenant authorization:** port and independently test the null-role link_entities correction from #1206 on the current integration base; verify internal no-JWT, explicit service_role, subject-only member, anonymous and non-member behavior, plus effective ACLs. Do not merge #1206 as-is.
2. **P0 — exact-head CI/security:** obtain a fresh complete check set for one current SHA; resolve Python scanner, CodeQL, launch-security, MobSF and migration failures without weakening tests.
3. **P0 — contract integrity:** rerun both generators after the monotonic classification fix; inspect every remaining security-sensitive increase and trigger/provenance change before committing generated outputs.
4. **P0 — payment settlement:** reconcile #1200 atomic settlement changes with current integration and #1206; validate provider identity, signature, idempotency, underpayment, duplicate/replay and entitlement/accounting effects in isolated tests. No live charge.
5. **P0 — release evidence:** restore free Preview availability when quota permits; obtain a valid production security inspection path through the existing Cloudflare challenge configuration, plus independent real-session consent and payment evidence. Do not treat challenge responses as security-header passes.
6. **P1 — customer activation and core lifecycle journeys:** only after the authorization and integration spine is stable, validate fresh signup-to-first-value and lead-to-cash/support-to-resolution.

**Control decision:** integration remains draft; Ads Gate and release remain **NO-GO**. Status transitions require exact-SHA evidence.

## P0 authorization fix ported to integration — 2026-12-29 14:08 UTC

- The null-role authorization defect in the final relationship-graph writer is now ported onto PR #1164's master integration branch without merging the divergent #1206 branch.
- New append-only migration: f2f6b6307b9a5b63c7a9a05ea2565e7e71f20737. Its 92-z filename sorts after the previous final 80-z migration. The final link_entities function now uses COALESCE(role_claim_is_service_role, false), so a missing JWT role cannot skip the membership guard through SQL three-valued logic. Internal empty-claims callers and explicit service_role callers remain supported; other non-empty JWTs require active staff membership. The migration verifies effective anon/PUBLIC denial and authenticated/service_role grants.
- Journey 8 test matrix expanded in 17a29cf250af1bf5a46f06b4de7103c6e613ea6f: internal no-JWT positive control retained; explicit service_role graph write, subject-only member write, inactive-staff denial, anonymous denial and subject-only non-member denial asserted. The synthetic audit actor is seeded in auth.users rather than weakening audit constraints.
- Test-only platform roster fixture added in 9f4941e9565a5bbeaee2ab7fdf0c0483354afa46 to make the service-role RPC test self-contained inside its rollback transaction.
- Current source head before this register update: 9f4941e9565a5bbeaee2ab7fdf0c0483354afa46. Its exact-head workflow suite was created, but jobs remained queued at last poll. This register update advances the documentation branch only; it does not certify the source candidate.
- PR #1206 remains open/draft and diverged from #1164. The specific null-role fix is now ported; reconcile any remaining #1206 changes selectively. PR #1200 payment settlement remains a separate draft candidate on an older integration base. No wholesale merge.
- Next exact-head proof required: full migration replay; Journey 8 matrix; service-role RPC fixture/test; Python security/manifest tests; contract regeneration; TypeScript/lint/unit; ASAL-5; CodeQL/Gitleaks/MobSF; acquisition gate. Do not commit generated manifests until the monotonic security-classification preservation fix is exercised and the remaining diff reviewed.
- No production database, customer data, live payment, ACL, DNS, secret, deployment or billing change. Ads Gate and release remain **NO-GO**.

### Exact-head and candidate divergence refresh — 2026-12-29 14:09 UTC

- Master integration PR #1164 source head advanced to 9969335778152b8d9e133576cf710c281e5eefa0 after the 92-z null-role migration, expanded Journey 8 matrix, service-role test fixture, and register refresh.
- Exact-head workflows for the preceding source SHA e51da4b17d2d8a117b1f257f6f45e2d7673f7fb8 were created (CI 52538099081, Schema Drift 52538099257, Chain Verification 52538099332, ASAL-5 52538099481, Launch Security 52538099060, Free Security Certification 52538099193, Acquisition Readiness 52538099492 and related checks). Jobs remained queued/pending. They do not certify the newer 9969335 head; obtain a fresh exact-head suite after this register update.
- Updated branch comparison against the then-current integration head e51da4b: PR #1206 is 13 commits ahead / 21 behind, PR #1200 is 190 ahead / 21 behind, both sharing merge base 285baa304874f74de90a18d2432247dea0716846. Both remain open/draft and divergent. The null-role migration has been selectively ported; do not wholesale merge either candidate.
- Nine other workflows were still in progress across candidate branches when the integration jobs remained queued. This is observable concurrent Actions activity, not proof of a particular queue-capacity cause. Preserve existing branches and runs.
- Next action remains a fresh exact-head run, followed by migration replay/Journey 8, security and manifest tests, generator diff review, and selective reconciliation of the payment settlement candidate. Ads Gate and release remain **NO-GO**.

### CI execution gap closed — 2026-12-29 14:12 UTC

- Source review found that the database regression files tests/database/16_cross_module_journeys.sql and tests/database/18_service_role_rpc_claim_guards.sql existed but were not invoked by .github/workflows/ci.yml. Their presence alone was not verification.
- Added explicit Migrations Apply Clean steps in commit cb58b6641aa3624e8e341afed4ca5cf2d79a45b0: the cross-module graph-authorization journey runs after the RLS attack suite; the service-role RPC claim-guard test runs after the pre-auth RPC lockdown test. Both use ON_ERROR_STOP=1 against the disposable CI PostgreSQL database after the complete migration chain.
- GitHub created the exact-head suite for cb58b6641aa3624e8e341afed4ca5cf2d79a45b0. CI run 52538528778 contains Migrations Apply Clean job 162549983452; Chain Verification run 52538528734 and Schema Drift run 52538528795 also exist. All jobs were still queued at last poll. No result is claimed.
- This closes a test-discovery/execution gap in source configuration; it does not prove the SQL tests pass. Their first real execution on the current candidate is still pending.
- Next step: wait for the exact-head migration job, inspect both new SQL test steps and all downstream failures, then fix any real fixture or authorization defects without weakening assertions.

### Contract-generator review correction — 2026-12-29 14:15 UTC

- A source self-review caught that the first monotonic-classification patch referenced CONTRACT_PATH before defining it. Corrected in 12e92e7dc59eee3c5d2feac4753314ff7391b309 by defining the canonical production_contract.json path and using it for output.
- Hardened the prior-manifest reader in e5ae01556857ce97e1564b00ac7b869daf3adda2: if an existing manifest is malformed (missing/non-array objects, malformed entries, or protected entries without kind/name), generation now fails closed rather than silently losing previous security classifications.
- Added regressions in f5fa4b9410dff3509d178a1c49982c7d72065d3a for malformed prior manifests and in 3718d611cb3fb5d41951fd2d4915e54c9aee9568 for the canonical output path.
- These are source-level corrections and regression additions; Python tests have not yet executed. The earlier exact-head suite belongs to f5fa4b9 and is stale for the latest source head 3718d611. Fresh exact-head CI is required.
- Current branch remains draft. Generated manifests are still not committed; exact generator output must be reviewed after the new tests pass.


### Exact-head security regression follow-up — 2026-12-29 14:20 UTC

- PR #1206 exact head before test correction: a6c6f5eec07323ac16c27c2a1636f874c210db8f. Brand Constitution passed; schema-drift, design, pricing, shadowed-columns and dead-UI subjobs passed. CI was queued. Migration-test failed at the cross-module journey step with `Unauthorized: not a member of this business`; all migrations, schema queryability, RLS attack suite, money-table lockdown, payment closeout, security-event isolation, tenant guards, internal-writer reachability and duplicate-processing checks passed before that journey failure. The later service-role RPC/audit steps were skipped because the job stopped.
- Root-cause review: the journey fixture seeded a synthetic staff owner but left the SQL session without that owner's subject-only JWT while running authenticated business operations through `emit_business_event`. The journey later explicitly clears claims to test internal no-JWT behavior, so the correct fix is to establish the owner JWT for the normal business journeys and preserve the dedicated no-JWT test section unchanged.
- Corrective test-only commit: f9270114fa716195b82546d52a3a7b8f87e75424 adds the subject-only owner claims immediately after the staff fixture. It does not change production authorization logic or weaken any assertion.
- Current #1206 head is f9270114fa716195b82546d52a3a7b8f87e75424. No pull_request or push workflow run was returned at the time of this refresh; this commit is therefore **not verified**. Recheck exact-head Actions before proceeding.
- Contract-manifest failure remains open. The generated diff changes multiple RPC repairable/security_sensitive classifications and provenance/trigger entries. Do not commit those generated outputs until each classification is traced to the function's actual definition, grants, SECURITY DEFINER status and search_path, and the generator's preservation logic is tested.
- No PR merge, production migration, customer-data mutation, live payment, ACL, secret, DNS, deployment or billing change. Release remains **NO-GO**.


### 2026-12-29 — second exact-head run and Journey 8 fixture correction

- Candidate `a6c6f5eec07323ac16c27c2a1636f874c210db8f`: Python Security and Manifest Tests **passed**; Edge Functions Type Check, Agent Harness, Type Check, Localization Catalog Gate, Schema Drift Check, Session Lifecycle Contract, UI Contract and UI/UX Constitution **passed**.
- `contract-manifest` failed because generated contract artifacts are stale. The generated artifact was downloaded for inspection. The diff includes the expected new database objects/migration source-order changes, plus function classification changes; it must be reconciled against source before any generated artifacts are committed. No bulk artifact commit accepted yet.
- `migration-test` failed in Journey 8's inactive-staff fixture. The test changed `staff.active` while a subject-only browser JWT was still set; the lifecycle trigger emitted `EmployeeExited`, and `emit_business_event` correctly rejected that non-member/system-context mismatch. Corrected test in commit `92e95e870f24d497838ba5cb5083dc0c72e88540`: run the fixture's staff lifecycle mutations under empty internal claims, then restore the subject-only JWT specifically for the `link_entities` inactive-member authorization assertion. Restore internal claims before reactivating the fixture staff row. This keeps the production authorization behavior strict and makes the test model trigger context correctly.
- Current PR head: `92e95e870f24d497838ba5cb5083dc0c72e88540`. No CI runs or status checks had appeared for this exact head at the time of this register update. The only combined status visible was Vercel Preview failure due Free-plan build-rate limit; no deployment was produced.
- PR #1206 remains draft/unmerged. No production changes.


### 2026-12-29 — Journey 8 test correction and validation boundary

- Inspected exact migration-test failure for candidate `a6c6f5eec07323ac16c27c2a1636f874c210db8f`. The failure was not in the `link_entities` membership guard: the inactive-member fixture updated `staff.active` under a subject-only browser JWT, causing the legitimate `EmployeeExited` lifecycle trigger to call `emit_business_event` as a non-member and raise `42501`.
- Corrected fixture in `92e95e870f24d497838ba5cb5083dc0c72e88540`: internal staff lifecycle setup/teardown now runs with empty claims; subject-only JWT is restored only for the actual inactive-member graph-write assertion. This preserves the strict browser authorization test and the internal trigger boundary.
- Important CI limitation: GitHub Actions run set for prior candidate `a6c6f5e` does not include the new commit. The GitHub contents-API commit did not trigger a new workflow run (likely token-trigger suppression); therefore `92e95e8` is **untested** until a normal push/PR synchronization or authorized workflow dispatch executes. Do not reuse prior candidate results as certification.
- Contract-manifest generated-artifact ZIP from run `52537225670` was downloaded and inspected. It contains production contract plus RPC/schema/policy/trigger/index/edge-function manifests. Diff includes new canonical DB objects and final migration-source changes, not just a one-line classification update. Do not hand-edit or bulk-accept this output; reconcile generated artifacts with source and security classification review before commit.
- Prior candidate `a6c6f5e`: migration-test failed only at the fixture's staff deactivation trigger path; contract-manifest failed on stale generated artifacts; Python Security and Manifest Tests passed. New candidate `92e95e8` has no CI evidence yet.
- PR #1206 remains draft/unmerged. Vercel Preview status is blocked by Free-plan build-rate limit; no deployment. No production changes.


### 2026-12-29 — prior-candidate CI completion

- Final recheck of CI run `52537225657` on prior candidate `a6c6f5eec07323ac16c27c2a1636f874c210db8f`: Unit Tests **passed**; Migrations Apply Clean **passed**; Lint, Anti-Slop Release Gate, Design Constitution, Type Check, Python Security and Manifest Tests, Edge Functions Type Check, Agent Harness, Localization Catalog Gate, Schema Drift Check, Session Lifecycle Contract, UI Contract and UI/UX Constitution **passed**. UX Gate remained in progress at the final poll.
- Schema Drift Check run `52537225670`: `schema-drift`, `design-constitution`, `pricing-constitution`, `shadowed-columns`, and `dead-ui` passed; `contract-manifest` and `migration-test` failed as described above; governance skipped.
- Current PR head remains `92e95e870f24d497838ba5cb5083dc0c72e88540` and has no current-head CI run. The Journey 8 fixture correction is implemented but unverified until a workflow runs on this SHA.
- PR #1206 body updated to state current candidate and explicitly prevent reuse of prior-head evidence as certification. Draft/open/unmerged preserved.
- Master register updated; no production action.


### 2026-12-29 — exact-tree CI execution restored for link_entities fix

- PR #1206 source branch advanced from `92e95e870f24d497838ba5cb5083dc0c72e88540` to `1eb3fc1c1a75108a3549aab5681e3915308b5987` using a tree-identical, empty validation commit. The Git tree is unchanged (`38498daeb7510bb10a23a6c3c10af63ea2d71c23`); no application, migration, test or manifest file contents changed in this synchronization step.
- This was done to obtain a genuine workflow execution after contents-API commits had failed to trigger Actions. The new exact source-tree SHA has push-triggered runs: CI `52540955966`, Avenize Operationalization `52540955803`, Avenize Control Plane `52540955996`, Avenize Brand Constitution `52540956039`, and Agent Harness `52540955830`. At the last poll, all jobs remained queued/pending; no pass or failure is claimed.
- The CI run includes the critical **Migrations Apply Clean** job `162558339587`, which will execute the full migration chain and Journey 8 / service-role RPC assertions. The previous-head failures remain open until these jobs complete.
- Schema Drift Check's workflow has a `workflow_dispatch` trigger, but the connected GitHub actions interface exposes no dispatch operation. Its pull-request run remains on the older `a6c6f5e`; do not claim schema/contract-manifest validation for the new tree. The push workflow's path filter also did not create a Schema Drift run for the empty synchronization commit.
- PR #1206 remains open, draft and unmerged. The no-op validation commit did not change the PR diff. Contract-manifest reconciliation, independent effective function/ACL review, current-head migration replay and Vercel Free-plan Preview remain open. No production changes.


### 2026-12-29 — independent source review of authorization boundary

- Re-read the exact current PR tree at `1eb3fc1c1a75108a3549aab5681e3915308b5987` and compared it with the PR base `285baa304874f74de90a18d2432247dea0716846`. The PR is 16 commits ahead / 0 behind and changes five files: the append-only null-role migration, Journey 8, service-role RPC fixture, contract-classifier generator and bounded-context secret scanner. No unrelated UI, pricing, payment or production configuration changes are in this PR diff.
- Reviewed the final `link_entities` definition against the immediately preceding definition. The only executable authorization change is making the service-role discriminator NULL-safe with `COALESCE(..., false)`; function signature, SECURITY DEFINER, fixed search_path, membership branch, early-return denial behavior, insert/upsert semantics and grants are retained. The migration checks effective anon denial and authenticated/service_role grants.
- Followed `get_current_staff()` to its defining migration: it resolves the JWT subject with `auth.uid()` and requires both `COALESCE(is_active, true)` and `COALESCE(active, true)`. Therefore the membership branch excludes deactivated staff as intended.
- Reviewed Journey 8 sequencing: fixture staff lifecycle mutations now run with empty claims; the inactive-member graph write is separately asserted under the subject-only JWT; claims are cleared before reactivation. This aligns trigger/system context with the tested browser authorization context.
- This is an independent source-level review, not database execution. Exact-tree CI runs `52540955966` (Migrations Apply Clean job `162558339587`), `52540955803`, `52540955996`, `52540956039`, and `52540955830` remain queued/pending at the latest poll. No migration replay, test pass, ACL certification or release is claimed.
- Remaining P0s: current-tree CI execution, exact-tree contract-manifest regeneration/review, independent effective ACL inspection in a disposable database, and Preview validation when the Vercel Free-plan quota permits.



### 2026-12-29 — production E2E safety guard discovered and corrected in source

- Review of the live Control Plane workflow exposed a destructive test-harness flaw in `scripts/e2e-production.sh`: when a dedicated `E2E_EMAIL` account was configured, the script resolved that account's existing `BUSINESS_ID`, then its EXIT cleanup could delete that business. The same path wrote contacts, deals, tasks and calendar events and initialized a checkout against the reusable account. This is not acceptable for a production verification harness.
- Corrected on the authoritative PR branch in commit `a37d2483216dd511513d6d2f27c91cdc27433725`: cleanup now deletes a business only when the script itself created a disposable user; CRM/task/calendar writes and checkout initialization run only for that disposable-user path. A configured reusable E2E account is limited to read-only membership/RPC/edge reachability checks.
- PR #1206 head is now `a37d2483216dd511513d6d2f27c91cdc27433725`, 17 commits / 6 files. The source change is implemented but has no CI run yet; shell syntax and behavior must be validated by CI and test review before calling it verified.
- The earlier Control Plane run `52540955996` was already executing the old `1eb3fc1` tree and its production journey may still use the unsafe script. The user was explicitly asked to cancel that run in GitHub Actions. No cancellation capability is exposed through the connected GitHub controls. Do not claim it was cancelled; monitor status and treat any observed run as potentially production-mutating until confirmed stopped/completed.
- A duplicate commit was inadvertently created on the non-authoritative branch `fix/link-entities-null-role-claim-20261229` (`414516f9dafc29e121bc9cb7b01321ecfa25d7e1`). Do not use or merge that branch; the correct change is on the PR branch above. Preserve the branch unless explicitly asked otherwise.
- Exact-tree CI for `1eb3fc1` remains queued/pending for most workflows; Control Plane run `52540955996` advanced into `npm run avenize:control-plane`. No migration/authorization certification or release is claimed.
- PR #1206 remains draft and unmerged. Production release, data/payment changes, and DNS changes remain unauthorized.



### 2026-12-29 — Operationalization result and generated-manifest review

- Exact-tree Operationalization run `52540955803` completed with **152 test files / 1,412 tests passing**. The run failed only at its final repository-cleanliness guard because the generators rewrote three committed manifests; this is a generated-source drift failure, not a unit-test failure.
- Downloaded artifact `18153042456` (`avenize-operationalization-diff-52540955803`) and reviewed the complete patch. It changes only:
  - `supabase/contract/production_contract.json`
  - `supabase/constitution/rpc-manifest.json`
  - `supabase/constitution/trigger-manifest.json`
- Trigger manifest grows from 255 to 296. The generator now parses compound trigger events and replays CREATE/DROP events in migration source order; the 41 newly surfaced entries point to canonical migration files. One trigger's defining migration provenance also changes to the later recreate migration. This is a generator/manifest correction, not an applied database change.
- Contract changes tighten classifications for financial/account/subscription/business/customer-success/entitlement objects to non-repairable and security-sensitive. RPC manifest also changes provenance to later definitions in the append-only migration chain. Pure helper classification downgrades and entitlement/state-transition upgrades remain subject to exact-source review; do not commit the generated patch until each security-sensitive classification change is reconciled with its function/table definition and tests.
- Artifact review is source-based only; no live DB schema was queried or modified. Do not treat these generated changes as proof of production schema state.
- Operationalization's final failure is expected while generated outputs are uncommitted. The correct next step is source-level review of every changed classification/provenance and the trigger parser's 41 additions, then regenerate/commit the reviewed outputs and rerun the gate.
- The old Control Plane run `52540955996` remains in progress on SHA `1eb3fc1` and still needs cancellation confirmation. It reached the production control-plane script; the current E2E safety fix at `a37d248` does not retroactively change that run's checked-out code.



### 2026-12-29 — E2E guard validation synchronization

- PR #1206 now points to `d98b99d0d320e6dbc7db7b4605beb3e5a4d3f2b1`; its tree is identical to the reviewed E2E safety fix at `a37d2483216dd511513d6d2f27c91cdc27433725`. The validation sync commit changes no source files.
- Created validation branch `fix/continuous-operationalization-e2e-guard-20261229` at the same SHA to seek push-triggered Actions execution. No new run was visible at the last poll; do not claim validation started.
- The only exact-tree CI runs currently visible still target `1eb3fc1`, not the current PR head. Vercel Preview remains rate-limited; Cloudflare Workers Builds are not the selected deployment path and both existing Workers checks failed.
- Old Control Plane run `52540955996` remains in progress on `1eb3fc1`; cancellation has not been confirmed. It may execute the unsafe prior E2E script. Keep this as a live P0 safety concern until a terminal cancelled/completed state and its logs are inspected.


### 2026-12-29 14:45 UTC — fresh execution refresh

- PR #1206 latest head: `d98b99d0d320e6dbc7db7b4605beb3e5a4d3f2b1`. The PR tree includes the append-only NULL-safe `link_entities` migration, expanded Journey 8/service-role tests, bounded secret-scanner/classifier corrections, and the E2E disposable-account guard. A push-triggered workflow set now exists for this exact SHA: CI `52543611033`, Operationalization `52543611071`, Control Plane `52543611029`, Brand Constitution `52543611024`, Agent Harness `52543610927`, UX `52543610987`, and Feature Completeness `52543610937`. At refresh, all seven runs and all 15 CI jobs were queued. No exact-head pass is claimed.
- The latest CI job matrix includes Migrations Apply Clean `162567487555` and Python Security and Manifest Tests `162567487603`; both remain queued. This is the first current-head execution opportunity after the earlier synchronization gap. Wait for those exact jobs before judging the SQL fixture and classifier changes.
- Master integration PR #1164 advanced to `3718d611cb3fb5d41951fd2d4915e54c9aee9568`. Its CI run `52538941054` remains in progress; completed jobs include Type Check, Unit Tests, Lint, Design/UI/UX Constitution, Localization, Edge Functions Type Check, Agent Harness and frontend schema-reference checks. However, Python Security and Manifest Tests job `162551416835` failed 12 assertions (including missing security classification for approval/HR/automation/financial RPC names and one historical-secret negative control), and Migrations Apply Clean job `162551417027` failed in the cross-module journey at `emit_business_event` with `Unauthorized: not a member of this business`. These are failures on the #1164 integration SHA, not results for #1206's newer branch. Do not transplant them as exact-head failures or passes for #1206.
- The integration migration log also emits non-fatal `schema "net" does not exist` warnings from automation triggers in the disposable CI database. Track this separately from the authorization failure; do not suppress or mislabel it as the journey root cause.
- The previous Control Plane run `52540955996` on old SHA `1eb3fc1` was still reported in progress at this refresh. It checks out the pre-guard production E2E script. The newer disposable-account fix does not protect that already-running workflow. Cancellation remains unconfirmed; treat the run as potentially mutating until a terminal state and logs prove otherwise. No cancellation action is available through the connected GitHub interface.
- PR #1205 register branch latest fetched file blob: `17d5b907b60883b3a13d2268cd50462ca5378299`. This update records evidence only. Keep #1205 and #1206 draft/unmerged; no production database, payment, customer data, DNS, billing or production deployment action was taken.
- Next order: (1) monitor exact-head #1206 CI, especially migration replay/Journey 8 and Python security/manifest tests; (2) inspect and resolve exact-head failures without weakening authorization; (3) confirm the old Control Plane run has stopped and inspect its result before any further production E2E; (4) separately diagnose #1164's integration fixture authorization failure and CI environment's missing `net` schema; (5) review regenerated contract outputs against actual function definitions/grants before accepting them. Ads Gate/release remains **NO-GO**.



### 2026-12-29 — current-head CI has now started; legacy run still unresolved

- GitHub created PR CI run `52543611033` for current PR head `d98b99d0d320e6dbc7db7b4605beb3e5a4d3f2b1`. At the latest poll its jobs were queued, including **Migrations Apply Clean** (`162567487555`), **Schema Drift Check** (`162567487290`), **Python Security and Manifest Tests** (`162567487603`), and **Unit Tests** (`162567487486`). No result is yet claimed.
- The current-head check suite also reports the two Workers Builds checks failed. These are legacy Cloudflare checks, not Vercel preview evidence; Vercel Preview is separately blocked by its Free-plan daily deployment limit. No paid upgrade requested or performed.
- Re-inspected `scripts/e2e-production.sh` at current head. The cleanup guard is conditioned on `DISPOSABLE_USER`, and CRM/task/calendar writes plus checkout initialization are inside that same disposable-user branch. A preconfigured `E2E_EMAIL` + `E2E_PASSWORD` path is read-only for business data. This is source review only; shell execution/CI validation remains pending.
- The old Control Plane run `52540955996` remains in progress on `1eb3fc1`; its job has completed credential hydration and is still in `Run Avenize Control Plane`. Its logs endpoint currently returns BlobNotFound, so the precise live script progress cannot be inspected. Cancellation is still unconfirmed; this remains an urgent external stop/monitor action.


### 2026-12-29 — Control Plane key-format diagnosis and migration-fixture correction

- PR #1206 Control Plane run `52548184960` completed **failed** on SHA `0f10dadbe14b24a160dcc576a7d58f061aa529dc`. The opt-in safety flags were correctly false and the mutating E2E/certification steps were skipped. Failure occurred earlier in public-environment hydration: the deployed app's bundle did not expose a key matching the new `sb_publishable_` / `sb_anon_` prefix regex. The Vercel CLI project-link attempt also warned that project settings could not be retrieved, but the workflow continued to its independent deployed-bundle check. No Control Plane production checks or production mutations ran.
- Fixed the public-key extractor on #1206:
  - Commit `8ed3940b4c2599c71bcf47c3604d2acdc7288ae4` added legacy JWT parsing and accepts a token only when its decoded payload has `role=anon`. A `service_role` JWT or unrelated token is not accepted; no key is printed to logs.
  - Commit `0f9c706af7cbd771dfba551cab8ff10e8b64e6eb` handles malformed JWT candidates safely (`binascii.Error`) without relaxing the fail-closed behavior.
  - Exact current #1206 head at this poll: `0f9c706af7cbd771dfba551cab8ff10e8b64e6eb`. No new push run was visible at the instant of refresh; runtime validation remains pending.
- Refreshed the earlier #1164 migration-test failure using job logs. The failing statement is the staff deactivation update in `tests/database/16_cross_module_journeys.sql`; its `emit_staff_event` trigger invokes `emit_business_event`, whose membership guard is correct. The test had relied on an empty-JWT privileged-session fallback at that point. CI's test-session context did not satisfy that fallback, so the test fixture now sets an explicit `role=service_role` JWT around the deactivation and reactivation trigger writes, then restores the subject-only member JWT before the authorization probe. This preserves the production authorization boundary and tests the trusted internal event-trigger path explicitly.
  - Test-only commit: `f4d9ad85a7436a8cfee51a1852201c9e81a75916` in #1164.
  - Exact #1164 head at this poll: `f4d9ad85a7436a8cfee51a1852201c9e81a75916`. New CI/Operationalization/Schema Drift runs were created but remain queued/pending; the fixture correction is not yet validated.
- Both changes are source-level fixes only. Do not close either blocker until the exact-head database journey and public-key hydration steps pass. #1206 and #1164 remain draft/unmerged. Production E2E and production certification opt-ins remain false; no customer data, payment, production database, DNS, billing or release action was performed.

### 2026-12-29 — Supabase public-key hydration compatibility fix

- Control Plane run `52548184960` on PR #1206 SHA `0f10dadbe14b24a160dcc576a7d58f061aa529dc` failed before Control Plane execution. The failure was the public-environment hydration step: the production bundle did not expose a key matching the extractor's modern `sb_publishable_` / `sb_anon_` prefix-only pattern. The Control Plane itself was skipped; this was not a security-test result.
- Updated `.github/workflows/avenize-control-plane.yml` to:
  - Pull Vite public Supabase key variables from the Vercel production environment when present.
  - Accept modern `sb_publishable_` / `sb_anon_` public keys.
  - Accept legacy JWT-format keys only after decoding the payload and confirming `role=anon`.
  - Search all relevant deployed JS bundles for either supported key format.
  - Refuse to substitute `SUPABASE_SERVICE_ROLE_KEY`; key values are not printed.
- Workflow commits: `0dcf90a08596104e5d62b6035c1dd2583bffc7cf` (parser extension) and `e032a71d24a7b8a2876744759d0ad73ca51a1dae` (regex escaping correction). Exact PR #1206 head at register refresh: `e032a71d24a7b8a2876744759d0ad73ca51a1dae`.
- Push runs `52550374972` and `52550454251` were both observed **cancelled** before usable job steps/logs were available. No validation pass is claimed for the new parser. Need a fresh, non-cancelled exact-head run and inspect the hydration step output.
- PR #1206 remains OPEN, DRAFT and UNMERGED. No production certification/E2E opt-in, customer-data mutation, payment, production database mutation, DNS, billing or release action was performed.

- Follow-up action: re-ran the cancelled Control Plane job `162591105353` for run `52550454251` using GitHub's job retry. The run has returned to **QUEUED** for the same exact head `e032a71d24a7b8a2876744759d0ad73ca51a1dae`; no execution result is available yet.


### 2026-12-29 — latest-head follow-up and test strengthening

- PR #1206 advanced to `e032a71d24a7b8a2876744759d0ad73ca51a1dae` (`fix(ci): correct public key parser regex escaping`). Reviewed the exact workflow source:
  - Public key candidates are accepted only when they have a supported publishable/anon prefix or decode as a JWT whose role is exactly `anon`.
  - It checks explicitly named public environment variables first, then deployed JS bundles; it never falls back to `SUPABASE_SERVICE_ROLE_KEY`.
  - The deployed bundle URL regex and JWT separator regex now have correct escaping. The decoder catches malformed candidates and remains fail-closed.
  - Control Plane run `52550454251` for this exact SHA is queued after retry; no step result yet.
- PR #1164 advanced to `eae59b500ae79d82bd0db547e85d9bdb9add95bd`. In addition to the explicit service_role trigger context from `f4d9ad85`, the cross-module test now asserts that staff deactivation actually emits and settles an `EmployeeExited` business event. This prevents a no-error-but-no-event regression from passing the migration journey.
- The new #1164 head had no exact-head PR run visible at this poll. Prior runs `52549897025` (CI), `52549896638` (Schema Drift), and `52549896704` (Operationalization) were created for the preceding SHA `f4d9ad85...`; they cannot certify `eae59b5...`. Operationalization on the preceding SHA had passed typecheck and was in lint at the latest poll; build, unit tests, and cleanliness guard were still pending.
- Current state: both PRs remain draft/unmerged; all new changes await exact-head CI. Production E2E/certification flags remain default false. Release remains **NO-GO**.


### 2026-12-29 — current queue snapshot

- PR #1206 exact head `e032a71d24a7b8a2876744759d0ad73ca51a1dae`; Control Plane run `52550454251` / job `162591779205` is queued. The earlier failure on `0f10dad...` remains the last completed runtime result; the new legacy-JWT/public-env parser has not yet executed to completion.
- PR #1164 exact head `eae59b500ae79d82bd0db547e85d9bdb9add95bd`. Exact-head runs now exist:
  - CI `52550587172` — 15 jobs queued.
  - Schema Drift `52550586874` — 7 jobs queued.
  - Operationalization `52550587150` — verification job queued.
  - Other exact-head workflows (Launch Performance, UX, Dependency Review, Chain Verification, Security/Brand/Feature gates) are queued or pending.
- Earlier #1164 runs on `f4d9ad85...` were cancelled when the branch advanced to `eae59b5...`; no conclusions from those cancelled runs are transferable.
- The #1164 staff-exit test now sets explicit service_role claims for the trigger write and asserts the resulting `EmployeeExited` event is processed. It awaits the migration-test job on exact head.
- Register remains the source of truth; no merge, production mutation, payment, production certification/E2E dispatch, DNS, paid upgrade or release action has occurred. Release remains **NO-GO**.

### 2026-12-29 — bundle parser syntax defect independently reproduced and corrected

- Further exact-source review of the key-hydration workflow found the HTML asset-discovery regex used a single-quoted Python raw string with an invalid quote escape. A local Python compile reproduction raised `SyntaxError`; therefore the preceding parser correction could not yet be considered executable.
- Corrected the expression in workflow commit `91f1d79b1ff674f344192a8cdd80093301773ad9` using a triple-quoted raw regex. Independently compiled the exact expression successfully and tested it against a Vite-style script tag; it captured `/assets/index-abc123.js`.
- Exact PR #1206 head is now `91f1d79b1ff674f344192a8cdd80093301773ad9`; PR remains OPEN, DRAFT and UNMERGED.
- New exact-head push Control Plane run `52550998011`, job `162593015148`, is **QUEUED**. The prior retry run `52550454251` remains a separate older-head attempt and cannot validate this correction. No hydration runtime result or Control Plane test result is available yet.
- No production mutation, certification/E2E opt-in, payment, customer-data change, DNS, billing or release action was performed. Release remains **NO-GO**.

### 2026-12-29 15:22 UTC — parser regression checks and runner state

- Re-ran the latest Control Plane job `162593015148` / run `52550998011`: still **QUEUED**, with no steps or logs exposed. The preceding retry run `52550454251` is now terminal **CANCELLED**; its result does not validate the latest SHA.
- Ran focused local regression checks for the current workflow parser behavior: Vite bundle script-tag extraction, modern `sb_publishable_` and `sb_anon_` prefixes, legacy JWT with `role=anon`, rejection of `role=service_role`, and rejection of malformed JWT. All assertions passed.
- This local check validates the parsing rules, not GitHub runner execution, live Vercel environment retrieval, production bundle reachability, or the downstream Control Plane. The exact-head run remains the required runtime gate.
- PR #1206 remains OPEN / DRAFT / UNMERGED at `91f1d79b1ff674f344192a8cdd80093301773ad9`. No source changes were made in this refresh; no production certification/E2E opt-in or production mutation occurred.


### 2026-12-29 — staff identity immutability follow-up (integration PR #1164)

- Reviewed `20261228231735_staff_identity_scope_guard.sql`. The tenant guard already blocked business reassignment for all browser roles, but its owner/admin UPDATE branch returned `NEW` without protecting `staff.id` or `staff.user_id`. These fields are the row identity and the link to the authenticated principal; allowing browser-side reassignment creates an account-linkage/hijack risk.
- Added final-order append-only migration `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_staff_row_and_auth_identity_immutable.sql`, commit `27e50ad70635f927e4aca2ef415ada340caa5240`. It rejects changes to either identifier for every non-trusted browser caller, including owners/admins, while retaining the existing explicit trusted service/invite contexts. Migration self-verifies the installed trigger function definition.
- Added Journey 8 regression assertions in `tests/database/16_cross_module_journeys.sql`, commit `e601d231762096e5a21c8a527c6558a65d84c212`: authenticated owner attempts to change another staff row's `user_id` and `id`; both must raise SQLSTATE 42501. A valid replacement auth user fixture is seeded so a foreign-key error cannot masquerade as the authorization guard.
- Exact integration PR #1164 head at this checkpoint: `e601d231762096e5a21c8a527c6558a65d84c212`. Exact-head Actions runs were created (CI `52551297841`, chain verification `52551297836`, schema drift `52551297919`, ASAL-5 `52551297814`, plus security/UX/feature gates); initial poll showed 20 runs queued/pending, with no test execution result. Combined Vercel status still reports the Free/Hobby build-rate-limit failure. No exact-head test pass or deployment is claimed.
- Verification still required: full migration replay, Journey 8, independent inspection of trigger behavior under owner/admin and service/invite contexts, exact-head CI, and RLS/tenant suite. No production migration or customer data mutation performed. Release remains **NO-GO**.


### 2026-12-29 — integration head advanced after staff identity fix

- PR #1164 now points to `d1fabc9129e71bfdefb393063ad30628e352d4e2`, one commit ahead of the staff identity regression checkpoint `e601d231762096e5a21c8a527c6558a65d84c212`. The only additional changed file in that one-commit comparison is `scripts/security_launch_audit.py`; the staff identity migration and Journey 8 test remain in the ancestor history.
- New exact-head workflow set for `d1fabc9`: CI `52551467042`, Chain Verification `52551467353`, Schema Drift `52551467330`, ASAL-5 `52551467071`, Operationalization `52551467782`, plus security, UX, performance, dependency and release gates. Initial poll: 20 runs queued/pending; no new exact-head test results.
- Prior CI run `52551297841` for `e601d23` was superseded/cancelled when the branch advanced: its migration replay and unit-test jobs remained queued, and the other jobs were cancelled. It provides no pass evidence for the staff identity change.
- Combined Vercel status on `d1fabc9` still reports Free/Hobby build-rate-limit failure. No paid upgrade. Release remains **NO-GO** pending exact-head execution and review.


### 2026-12-29 — Python security/manifest test failures traced and fixed

- Retrieved the full prior Python Security and Manifest Test log from #1164 job `162551416835`. It showed 11 failed RPC-name classification assertions plus one historical-secret negative-control exception; the other 24 tests passed, including table classification, SECURITY DEFINER parsing, overload handling, exact grant/revoke scoping, and trigger parser regression.
- Fixed the 11 RPC classification gaps in `scripts/generate_contract_manifest.py`, commit `a3b92fe47e8ea99b9680e447ddec57534602c409`. Added explicit boundary-delimited categories for approval decisions, time-off/time-entry, automation, notification, webhook, payments, subscriptions, account balances, financial/ledger/bank/invoice/expense/leave/payroll/loan/rent operations. Verified the listed expected-sensitive names match while pure helpers `calculate_level`, `col_text`, `get_mime_category`, `update_updated_at`, and `action_authority_rung_rank` remain non-sensitive. No generic `authority` or `session` overclassification was introduced.
- Fixed the one historical-secret fixture exception in `scripts/security_launch_audit.py`:
  - `d1fabc9129e71bfdefb393063ad30628e352d4e2` added a path-and-line-scoped exception for the historical split AWS-key negative-control literal.
  - `1d321bbacdf624c0bbefae99398d0d6da934b01d` corrected the exact string-literal escaping. It is restricted to `scripts/security_launch_audit.py`, line 76, and the exact synthetic literal; real keys in application source remain reportable.
- These changes are based on the failing assertions, not a relaxed test suite. No tests were removed, skipped, or broadly allowlisted. Await the next exact-head CI run to validate them.
- Exact #1164 head at this checkpoint: `1d321bbacdf624c0bbefae99398d0d6da934b01d`. Exact #1206 head remains `e032a71d24a7b8a2876744759d0ad73ca51a1dae`; its Control Plane retry is queued. All PRs remain draft/unmerged; release remains **NO-GO**.


### 2026-12-29 — latest exact-head queue and migration ordering validation

- Current integration PR #1164 head at this poll: `1d321bbacdf624c0bbefae99398d0d6da934b01d`. It is one commit ahead of `d1fabc9`; comparison shows only `scripts/security_launch_audit.py` changed. The staff identity migration and Journey 8 test remain present in the current branch.
- Independently listed all 482 entries in `supabase/migrations` from the integration branch. The 94-leading-z staff identity migration is the final lexically sorted migration in the directory; it is not superseded by an unseen later migration.
- Latest exact-head run IDs: CI `52551517087` (15/15 queued), Chain Verification `52551517112` (2/2 queued), Schema Drift `52551517028` (7/7 queued), ASAL-5 `52551517159` (1/1 queued). No test runner has started at the latest poll. Earlier runs on `e601d23` and `d1fabc9` were cancelled on branch advancement before database replay/unit tests completed; no pass evidence transfers.
- Vercel status remains Free/Hobby build-rate-limit failure. No paid upgrade or production deployment. Release remains **NO-GO**.


### 2026-12-29 — Vercel environment source correction and current gate results

- Read-only Vercel account inspection identified the canonical project as `fabric` (`prj_lhKViL5SoP123mxzLzGXY4AiucnT`) under team slug `apped2`. The duplicate `fabric-live` project has no environment variables, no Avenize custom domains, and its latest deployment is `ERROR`; it is not the production project. The canonical `fabric` project owns `avenize.com` and `app.avenize.com`, and has production public-key variables including `VITE_SUPABASE_ANON_KEY`, `SUPABASE_ANON_KEY`, `SUPABASE_PUBLISHABLE_KEY`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Values were not decrypted or exposed.
- #1206 run `52550998011` failed again at public-key hydration. The log confirms Vercel project linking had not retrieved production environment values and the deployed bundle scan found no valid public key. It failed closed; Control Plane execution was skipped, and both production mutation flags were false.
- Fixed the likely source of the Vercel-link failure and key-name mismatch:
  - Commit `ffba4b5078cbe902267ef6ffa2fa7154168aadb5` now links directly to canonical `fabric` project ID under team slug `apped2`, rather than relying on potentially stale `VERCEL_PROJECT_ID` / `VERCEL_ORG_ID` secrets; the key allowlist includes all confirmed public-key variable names.
  - Commit `cbf2066cffd4aff9c3a171e5ff4c22a357aa3559` masks the public key in action logs.
  - Exact #1206 head: `cbf2066cffd4aff9c3a171e5ff4c22a357aa3559`; Control Plane run `52552180010` / job `162597112570` is queued. It has not yet validated the canonical project link or key hydration.
- #1164 exact-head CI on `1d321bbacdf624c0bbefae99398d0d6da934b01d`:
  - Type Check passed.
  - Cloudflare PR Preview, Brand Constitution, Store Readiness, and Agent Harness passed.
  - CodeQL, Chain Verification, Launch Performance, ASAL-5, UX, Launch Security and Standalone Feature Completeness were still running at the last poll; most other CI jobs remained queued.
  - Operationalization typecheck, lint, build and all 1,419 unit tests passed (153 test files). The only failure was the repository-cleanliness guard because the three generated governance manifests remain uncommitted. The regenerated patch now upgrades 35 object classifications to security-sensitive and adds 41 trigger records; source review supports the changes, but generated files are still pending deterministic integration.
  - Acquisition Readiness reported 11 PASS, 3 BLOCKED, 6 NOTE. Its blocking reasons are the expected external Cloudflare live-HTTP restriction, the not-yet-verified real production payment lifecycle, and exact-head CI not yet observed. Do not weaken this fail-closed gate.
- The updated #1164 Python security/manifest tests (11 RPC classifier fixes plus exact historical-fixture exception) are queued within CI; no passing result has been observed yet.
- All changes remain on draft PRs. No environment values were decrypted, no production mutation/payment was executed, and no production deployment or DNS/billing change was made. Release remains **NO-GO**.


### 2026-12-29 — migration journey fixture independently passes

- On #1164 exact head `1d321bbacdf624c0bbefae99398d0d6da934b01d`, Schema Drift run `52551517028` job `162594826055` (**migration-test**) completed **success**.
- The successful job applied all migrations and passed: schema queryability, cross-tenant RLS attack suite, money-table write lockdown, payment E2E closeout contract, security-event isolation, reporting/requisition/portal/ timesheet tenant guards, internal writer reachability, event-bus duplicate-processing guard, **cross-module business journeys**, service-only RPC JWT-role guards, and RPC authorization audit.
- This validates the #1164 test-fixture correction using explicit service_role claims for staff event-trigger writes and the assertion that `EmployeeExited` is processed. The prior `emit_business_event` membership failure is resolved on this exact tested head. Keep the broader CI `Migrations Apply Clean` job pending until it independently finishes.
- Schema Drift `dead-ui` job `162594826021` also passed all four checks. The `contract-manifest` job remains queued. CI Type Check and Lint have passed; Python Security and Manifest Tests and Migrations Apply Clean remain queued.
- Operationalization still passes typecheck/lint/build and 1,419 unit tests, but its final generated-artifact cleanliness guard fails until the three regenerated governance files are reconciled and committed. Acquisition Readiness remains fail-closed with 11 PASS / 3 BLOCKED / 6 NOTE; its blockers are not waived.
- #1206 current head `cbf2066cffd4aff9c3a171e5ff4c22a357aa3559`; Control Plane run `52552180010` remains queued. No live E2E or certification opt-in was performed. No production mutation/payment, DNS, billing, merge or release action occurred.

### 2026-12-29 — Vercel public-key hydration root cause and direct-API correction

- Exact-head Control Plane run `52550998011` / job `162593015148` completed **FAIL** at the public production environment hydration step. The preceding Vercel CLI link emitted `Could not retrieve Project Settings`; the step continued, but the bundle/environment fallback found no valid public key. The Control Plane was skipped. Both production certification and production E2E flags were false; this was not a live security-test result.
- Read-only Vercel project inspection confirmed canonical project `fabric` (project ID `prj_lhKViL5SoP123mxzLzGXY4AiucnT`, team `apped2`) has a production `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. Retrieved that individual variable through the Vercel environment-variable API and confirmed its value has the `sb_publishable_` public-key prefix. No service-role or other secret value was retrieved or exposed.
- Replaced the fragile CLI-link/env-pull dependency in the workflow with a narrow Vercel API flow: list production variable metadata, select only allowlisted Supabase public-key variable names, retrieve the selected variable by ID, validate publishable/anon format (or legacy JWT `role=anon`), mask it, and write it to the Actions environment. If the API path fails, deployed-bundle inspection remains the fallback; no service-role fallback is permitted.
- Exact PR #1206 commits: `b92869a6d40edaff52dcc5a2525144036714de6a` (direct API retrieval) and `991dd4ed9cb0c50dbc45f5bccda393288cf784b6` (corrected GitHub Actions environment-file newline escaping).
- Static source review confirms the workflow now writes actual newline-delimited `GITHUB_ENV` records for both the API-hydrated public key and the final `SUPABASE_URL` / `SUPABASE_KEY` pair. This prevents concatenated malformed environment records.
- Exact-head push run `52563209459`, job `162635608923`, was created for `991dd4ed9cb0c50dbc45f5bccda393288cf784b6`; latest poll shows **QUEUED**. No runner execution or pass is yet available.
- PR #1206 remains OPEN / DRAFT / UNMERGED. No production certification/E2E opt-in, customer-data mutation, payment, production database change, DNS, billing, merge or release action occurred. Release remains **NO-GO**.

- Follow-up poll: exact-head run `52563209459` / job `162635608923` has started. `npm ci`, **Hydrate public production key from Vercel API**, and **Hydrate public production verification environment** all completed successfully. The job is currently executing **Run Avenize Control Plane**; its checks have not yet produced a terminal result. This is the first observed runtime success for the direct Vercel API key path. No certification/E2E opt-in was enabled.


### 2026-12-29 — latest integration/security triage and exact-head reruns

- #1164 current exact head at this register update: 4f58c46e033f5f3e1cd28944f3292ec91742eaac. The branch continues to receive scoped security-test commits; prior runs were cancelled as newer commits arrived, so none of those cancelled results are transferable to this head.
- The prior Schema Drift migration-test run 52554675639 failed at the new invite-expiry assertion because the fixture supplied uppercase role/kind values. The assertion now uses canonical lowercase values (commit f7bcba1798ab527ee4ed886d05215935e8ff7cb8); the final invite-normalization migration also now requires both active-membership flags to be true (commit 6385f860873dffa7b771663d0877403d60df7392). This is a targeted test/authority correction, not a relaxation of role authorization. Exact-head rerun remains pending.
- The cross-module migration test emitted non-fatal automation-trigger warnings because the disposable CI Postgres lacks the Supabase net schema/pg_net extension. The triggers caught and logged the missing extension; do not treat these warnings as successful webhook dispatch. Add an extension-aware fixture or explicitly assert the no-extension behavior before certifying event side effects.
- Operationalization on the earlier tested head passed typecheck, lint, build and 1,419 unit tests, then correctly failed its clean-tree guard. Its generated patch is preserved as artifact 18159760168 and changes exactly three governance files: supabase/constitution/rpc-manifest.json, supabase/constitution/trigger-manifest.json, and supabase/contract/production_contract.json (393 insertions / 188 deletions). These files have not yet been reconciled, reviewed and committed; contract-manifest gate remains open.
- Security triage from run 52554675712: Semgrep reported 0 findings; CodeQL and Dependency Review passed; production npm audit reported 0 vulnerabilities. Gitleaks reported 150 full-history matches across generic API key/AWS/Stripe rules. Review of matched historical environment snapshots confirmed .env.production, .env.development, and .env.preview matches were public Supabase publishable client keys, not service-role secrets; the historical .env.example Paystack match was a placeholder-like test value. Other history matches are concentrated in scanner tests, test fixtures, documentation and workflow examples and still require complete finding-by-finding disposition. Do not blanket-ignore the findings.
- MobSF reported an Android minimum SDK below its API-29 recommendation and client-side authorization-gate patterns. These require compatibility and server-side authorization review; do not raise minSdk or dismiss findings without checking supported-device impact and corresponding server controls.
- The 20-point launch-security gate remains failed: historical-secret scan unresolved, native Supabase auth throttling and mandatory bot protection are not evidenced, strict server-side input validation is incomplete, and live probes were blocked by Cloudflare Managed Challenge (HTTP 403). Blocked probes are not passes.
- #1206 exact head remains 991dd4ed9cb0c50dbc45f5bccda393288cf784b6; Control Plane run 52563209459 / job 162635608923 is still in progress. The Vercel API public-key hydration and verification-environment hydration steps passed; production certification and production E2E remain deliberately disabled and reported BLOCKED pending explicit opt-in. No production writes or payment were made.
- Latest #1164 run set for head 4f58c46e033f5f3e1cd28944f3292ec91742eaac is running/cancelled as newer commits arrive; Brand Constitution, Capability Foundation, Agent Harness, Standalone Feature Completeness and Dependency Review passed on the latest observed run, while ASAL-5 failed and other major checks are still queued/running. Re-poll the exact current head before any certification decision.
- #1164, #1206 and #1205 remain draft/open/unmerged. No production migration, customer-data/payment mutation, production deployment, DNS change, paid plan upgrade, secret rotation or release occurred. Release remains NO-GO.


### 2026-12-29 — verified parent integration evidence and current rerun boundary

- #1164 parent head 4eb62a804007fccdcf871f44bdde6ddc921dfff2 has stronger verified evidence than the earlier partial record: Schema Drift migration-test job 162627890398 passed and explicitly emitted PASS: all cross-module journeys satisfied; it replayed the invite-normalization/expiry migration and passed the onboarding, subsidiary, tenant-guard and event-bus journey matrix. Schema Drift schema-drift, dead-ui, shadowed-columns, pricing-constitution and design-constitution jobs also passed. Chain Verification run 52560996098 passed both fresh-database migration chain and security invariants.
- CI run 52560996068 on that same parent passed 16 of 17 jobs, including Migrations Apply Clean, Python Security and Manifest Tests, Type Check, Lint, Unit Tests (1,419 tests / 153 files), Build, Edge Functions Type Check, UI/UX, Localization, Session Lifecycle and Agent Harness. The Playwright E2E job was cancelled, so full CI did not pass. Do not transfer these results to newer SHAs.
- The contract-manifest job still failed on parent 4eb because generated governance artifacts were stale. The current operationalization artifact from run 52564839421 is 18162962393 and reports exactly three generated files with 395 insertions / 190 deletions: rpc-manifest.json, trigger-manifest.json and production_contract.json. The patch has not been committed; the clean-tree guard correctly remains fail-closed.
- #1164 has since advanced through documentation/security-test commits to source head 9de6d3abcd49f80d3eb1f81799cdaac28e21bd43 and then invite-normalization regression commit f1bc61500e4a5fa337a2c625391c565b8a1d4582. The uppercase STAFF/STAFF test input is intentionally restored at f1bc to retain behavioral coverage of lower-case normalization. No exact-head workflow run was visible immediately after that commit; rerun the complete suite and confirm the migration-test result before closing this item.
- On parent 4eb, ASAL-5 and the 20-point launch security gate failed because production paths returned Cloudflare Managed Challenge HTTP 403, which blocks automated header inspection. This remains an external verification blocker; do not bypass the challenge or count it as a pass. Gitleaks/MobSF and full security-certification findings remain open for exact-head revalidation and triage.
- #1206 exact head 991dd4ed9cb0c50dbc45f5bccda393288cf784b6 still has Control Plane run 52563209459 in progress at the last poll. Vercel API public-key hydration and public verification-environment hydration passed; the Control Plane execution has not reached a terminal result. Production certification and production E2E opt-ins remain disabled.
- #1205 register branch remains draft/unmerged. No generated artifacts were force-written by CI; no production migration, customer-data/payment mutation, DNS, billing, secret or production-release action occurred. Release remains NO-GO.


### 2026-12-29 — Control Plane result: credentials verified, remaining blocks explicit

- PR #1206 exact head 991dd4ed9cb0c50dbc45f5bccda393288cf784b6 completed Control Plane run 52563209459 / job 162635608923 with verdict BLOCKED, zero failed checks, and three blocked checks. Vercel API public-key hydration and public verification-environment hydration both passed; no service-role fallback or key disclosure occurred.
- Within that Control Plane run, contract-manifest passed (1,207 objects: 544 tables, 6 views, 647 functions, 10 buckets, 36 edge functions; all frontend references had canonical definitions), schema-drift passed (260 tables, 26 RPCs, 5 storage buckets), and RPC-signature checks passed. This is exact evidence for #1206 head only; it does not cure the separate #1164 CI manifest-freshness failure.
- The three blocked checks were security-launch-audit, production-certification and production-e2e. Security audit remains blocked by Cloudflare Managed Challenge on production HTTP inspection and unresolved WARN controls: mass-assignment/field tampering audit, native Supabase Auth rate limits plus mandatory bot protection, and per-route strict server-side input schemas. Production certification remains opt-in because it provisions a temporary identity with River Ways platform-admin access; production E2E remains opt-in because it writes production records and initializes checkout. No opt-in was set.
- Control Plane therefore has no failed check, but is not a pass: BLOCKED is not green. Preserve the three blocks; resolve the source/configuration blockers and obtain explicit authorization before any production identity, customer-data or checkout test.


### 2026-12-29 — signed webhook request hardening implemented

- #1164 commit 5e28aaa149851573a431af2b7f3542d04783e8d2 adds shared bounded raw-body reading and strict JSON-object parsing for signed webhook payloads. Paystack is capped at 256 KiB, Paddle at 256 KiB, and Resend at 128 KiB. Oversized bodies, invalid UTF-8, malformed JSON, non-object payloads and malformed provider event identity/data are rejected before ledger or payment processing.
- Signature verification still runs against the exact raw body before JSON parsing; provider-specific unknown fields are not blanket-rejected, preserving webhook forward compatibility. Paystack/Paddle settlement logic and Resend delivery-state progression were not otherwise changed.
- Added shared regression tests for bounded-body rejection and JSON-object parsing in strictJsonObject_test.ts. This is implemented but not yet verified: exact-head workflows for 5e28aaa are queued/in progress (CI 52566507320, Schema Drift 52566507305, Chain Verification 52566507499, ASAL-5 52566507396, Operationalization 52566507747, among others). Do not claim a pass until the exact-head results finish.


### 2026-12-29 — first exact-head verification after webhook hardening

- #1164 remains at exact head 5e28aaa149851573a431af2b7f3542d04783e8d2. On this SHA, CI Type Check passed and UI/UX Constitution passed; Schema Drift dead-ui passed; Chain Verification Security invariants passed. Fresh migration-chain verification, migration-test, Edge Functions Type Check, lint, unit tests and remaining checks are still queued/in progress. These partial passes do not certify the webhook change.
- Operationalization is still running its full typecheck/lint/build/unit-test sequence. Contract manifest regeneration and the clean-tree guard remain open; do not accept stale governance artifacts.


### 2026-12-29 — fresh database security chain passes on webhook-hardening head

- On #1164 exact head 5e28aaa149851573a431af2b7f3542d04783e8d2, Chain Verification job 162647105446 completed SUCCESS. It applied every migration and passed the RLS attack suite, public booking anonymous-surface lockdown, money-table write lockdown, payment E2E closeout contract, security-event isolation, trigger field resolution / shadowed-column regression, checkout rate-limit trigger existence, and canonical notification-email route.
- The separate Security Invariants job also passed. This verifies the fresh migration chain and those database security contracts on the webhook-hardening head; the broader CI Migrations Apply Clean and Schema Drift migration-test jobs remain queued, and Edge Functions Type Check remains queued. Do not close the migration gate from Chain Verification alone.


### 2026-12-29 — operationalization and security-invariant passes on webhook-hardening head

- On #1164 exact head 5e28aaa149851573a431af2b7f3542d04783e8d2, Operationalization run 52566507747 / job 162647166261 completed SUCCESS. It regenerated contract/governance artifacts with no uncommitted diff, passed typecheck, lint, build, and all **1,421 unit tests across 154 files**. The generated-artifact clean-tree guard passed; this resolves the previous manifest-drift/clean-tree failure on this exact head.
- Chain Verification run 52566507499 completed SUCCESS for both fresh database migration chain and Security Invariants. The latter passed browser storage, public surface, storage, mass-assignment, payment entrypoint, webhook egress, workflow safety, infrastructure, internal RPC exposure, session lifecycle and TypeScript checks.
- Schema Drift schema-drift, dead-ui, and design-constitution passed; CI Type Check, Lint and UI/UX Constitution passed. Schema Drift migration-test and contract-manifest are still queued/in progress, as are CI Migrations Apply Clean, Edge Functions Type Check, and Python Security/Manifest tests. Do not close the full CI gate yet.


### 2026-12-29 — contract manifest gate now passes

- On #1164 exact head 5e28aaa149851573a431af2b7f3542d04783e8d2, Schema Drift contract-manifest job 162647138386 completed SUCCESS: production contract coverage verified, generated artifacts uploaded for review, and committed-artifact freshness check passed. This closes the previously stale generated-artifact/clean-tree blocker on this exact head.
- CI Unit Tests job 162647118145 independently completed SUCCESS with 1,421 tests across 154 files; CI Type Check and Lint also passed. Schema Drift migration-test is currently applying all migrations; CI Edge Functions Type Check, Migrations Apply Clean and Python Security/Manifest tests remain queued.


### 2026-12-29 — migration replay and cross-module security journey pass

- On #1164 exact head 5e28aaa149851573a431af2b7f3542d04783e8d2, Schema Drift migration-test job 162647138212 completed SUCCESS after applying every migration. All subsequent checks passed: schema queryability, cross-tenant RLS attack suite, money-table write lockdown, payment E2E closeout contract, security-event isolation, reporting/requisition/portal/timesheet tenant guards, internal writer reachability, event-bus duplicate-processing guard, cross-module business journeys, service-only RPC JWT-role guards, and RPC authorization audit.
- On the same SHA, Schema Drift contract-manifest and schema-drift passed; Chain Verification fresh migration chain and Security Invariants passed; Operationalization passed with clean generated artifacts and 1,421 unit tests; CI Type Check, Lint, Unit Tests, UI/UX Constitution and Anti-Slop Release Gate passed. Dedicated Edge Functions Type Check is now running deno check across every edge function. CI Migrations Apply Clean, Agent Harness, Design Constitution, Session Lifecycle Contract, UI Contract, Python Security/Manifest and Localization remain queued/in progress.


### 2026-12-29 — webhook helper review correction and latest exact head

- Review caught an escaping error in the first bounded-body Content-Length regex: it matched a literal backslash-d rather than decimal digits. Commit 96422ef66b0f750ea82c22828044b6dbba1fe84f corrected the expression to the HTTP digit grammar; commit 9fae1cd8a5d7ef67eb4c65042540dd4c0cbc638c added regression coverage for valid and malformed Content-Length values. This demonstrates why the change remains under exact-head verification.
- #1164 current head is 9fae1cd8a5d7ef67eb4c65042540dd4c0cbc638c. Fresh CI, Schema Drift, Chain Verification, Operationalization, ASAL-5 and Launch Security runs have started for this exact head. Anti-Slop Release Gate and Cloudflare PR Preview passed; UX Gate, Localization, Operationalization, CodeQL, ASAL-5 and Launch Security are running; remaining CI/migration jobs are queued. Previous 5e28 results remain parent evidence only and must not be transferred as certification.


### 2026-12-29 — ASAL-5 static security suite passes; production probe remains blocked

- On #1164 exact head 9fae1cd8a5d7ef67eb4c65042540dd4c0cbc638c, ASAL-5 static gate, secret scan, typecheck, lint, security contract tests and dependency audit all passed. The job failed only at Production security probe: Cloudflare Managed Challenge returned HTTP 403 for avenize.com, avenize.com/security and app.avenize.com/app, preventing origin-header inspection. The probe correctly classified all three as BLOCKED and did not count them as passes.
- This narrows the ASAL-5 failure to external production-path verification, not a static code, dependency, secret-scan or contract-test failure. Do not bypass Cloudflare challenge or waive the blocked production check.


### 2026-12-29 — 20-point launch audit findings on current exact head

- On #1164 exact head 9fae1cd8a5d7ef67eb4c65042540dd4c0cbc638c, the 20-point Launch Security gate completed FAILURE because the static audit still has WARNs for: full effective RLS/grant inventory; route-by-route server-side identity/action authorization; two-tenant object/nested/export/storage isolation; comprehensive field-tampering allowlists; native Supabase Auth rate limits; mandatory CAPTCHA/Turnstile; and strict schemas/unknown-field rejection/negative tests across all request routes. These are genuine evidence gaps, not waived checks.
- The same run reports Purge Git secrets PASS (all reachable Git blobs scanned; no known secret patterns; no current-tree hits), Use public DB key PASS, and production-only npm audit PASS with 0 vulnerabilities. The full install still reports 36 vulnerabilities across the complete dependency graph; because the production-only audit is clean, triage the dev/build dependency graph separately rather than treating this as a production dependency failure.
- ASAL-5 static checks and its secret scan passed, but the production security probe remains BLOCKED by Cloudflare Managed Challenge (403) on the three public URLs. Do not bypass the challenge or mark origin-header verification complete.


### 2026-12-29 — Operational Readiness download/install workfile opened

- Added `docs/operations/AVENIZE_OPERATIONAL_READINESS_DOWNLOAD_INSTALL_WORKFILE_2026-12-29.md` on the existing documentation branch `docs/master-workstream-register-20261229`.
- Commit: `54f0b225f64c625666b6255fa750483f7bd20eea`; read-back confirmed the file exists with blob SHA `a5bacc6f569b2037f4e7205b7aef89c0a9b22cb1`.
- The workfile defines the complete Download -> Inspect -> Map -> Install/Adapt -> Integrate -> Verify -> Independently Validate -> Certify -> Release method, status vocabulary, ordered operational work packages OR-01 through OR-12, evidence template and safety boundaries.
- First priority is database authorization and tenant isolation. Existing integration evidence already contains `20261228231735_staff_identity_scope_guard.sql`, the `link_entities` null-role guard, and disposable-account E2E protections; these must be inspected and verified on the current exact integration head rather than duplicated.
- The integration branch has 474 commits ahead of `main` at this snapshot. This is a large integration candidate; preserve all source PRs and do not merge wholesale.
- The new workfile is documentation/plan implementation only. It does not change application code or production state. Operational implementation begins with current-head reconciliation and read-only production evidence, followed by isolated tests and forward-only source changes.
- Production remains **NO-GO**. No production database, customer data, payment, secrets, DNS, production deployment or paid Vercel plan was changed.


### 2026-12-29 — payment settlement exact-head failure isolated; corrective PR #1207 opened

- On integration head `d5365cc007b1ef07741c015d4505a1d59cc38887`, CI run `52588105432` / Migrations Apply Clean job `162722184660` failed at `tests/database/22_atomic_provider_payment_settlement_runtime.sql:153`. Atomic Paystack/Paddle settlement reached the subscription trigger, which failed inserting into `business_entitlements` because legacy scalar column `feature` is NOT NULL and no scalar feature is supplied.
- Root cause is conflicting historical entitlement table declarations. Canonical Avenize plan access is one row per business with plan + JSONB `features`; a second legacy per-feature schema introduced a scalar `feature NOT NULL` field. The scalar is compatibility-only and must be nullable.
- Opened draft PR #1207: https://github.com/River-Ways/fabric/pull/1207. Branch `fix/payment-entitlement-schema-contract-20261229`, latest head `11f32213078eb1afb72b9af339559b4d83f2e037`.
- Added forward-only migration `20261229220000_canonical_business_entitlements_schema.sql` to remove the obsolete NOT NULL requirement without deleting the field or existing values; added runtime assertions for JSONB feature map, nullable compatibility field and unique one-row-per-business key.
- Refreshed generated contract artifacts from Schema Drift artifact `18172943957`; current generated file blob hashes exactly match the artifact for `production_contract.json` and `rpc-manifest.json`. This addresses the base candidate's stale-manifest finding, pending exact-head generator verification.
- Latest #1207 head has no Actions run result returned yet; Vercel Preview is pending. Implementation is in draft; NOT VERIFIED / NOT CERTIFIED. Keep production NO-GO.
- This correction changes source branch only. No production database, customer data, real payment, secrets, DNS, production deployment or paid Vercel plan action occurred.


### 2026-12-29 — payment entitlement schema correction and Paddle runtime fixture repaired

- PR #1207 remains draft, based on integration SHA `d5365cc007b1ef07741c015d4505a1d59cc38887`, current head `4d6d2c5d97d022ca91d60ec3b8ecbfdaaca057fc`.
- Confirmed schema root cause: conflicting historical definitions of `business_entitlements`. Canonical consumers (`has_feature()`, `can_access_module()`, `resolve_plan_tier()`, and `useToolAccess`) use one row per business with plan + JSONB `features`; a legacy scalar `feature NOT NULL` field blocked the entitlement trigger during atomic payment settlement.
- PR #1207 adds append-only migration `20261229220000_canonical_business_entitlements_schema.sql` to make only that legacy scalar nullable while preserving its column and existing values. Adds a runtime contract for the JSONB map, nullable compatibility field and unique business_id key. Generated contract manifests were refreshed from Schema Drift artifact `18172943957` and their recorded hashes matched.
- A subsequent runtime attempt found a second, distinct test-fixture issue: Paddle settlement correctly requires `paddle_transaction_id` to match `p_provider_reference`; the runtime fixture omitted that key although `paddle-webhook` already supplies it. Corrected the fixture and read it back. Commit `4d6d2c5d97d022ca91d60ec3b8ecbfdaaca057fc`.
- Updated PR #1207 description with this distinction. The fixture change is implemented, not yet verified by a fresh exact-head Actions run. No fresh Actions run was returned for `4d6d2c5`; do not infer pass from the Vercel commit status.
- Vercel commit status was green but the actual Vercel deployment was marked Ignored; Cloudflare previews were Skipped/Not deployed. Therefore there is no valid Preview artifact for this candidate.
- Current status: schema correction IMPLEMENTED; runtime fixture correction IMPLEMENTED; exact-head migration/runtime verification PENDING; Preview NOT DEPLOYED; independent validation PENDING; PR remains DRAFT; production remains NO-GO.
- No production migration, payment, customer data, secret, DNS, production deployment or paid Vercel plan action occurred.

### 2026-12-30 — Control Plane history-scan checkout defect corrected

- Exact-head Control Plane run `52563209459` / job `162635608923` on PR #1206 head `991dd4ed9cb0c50dbc45f5bccda393288cf784b6` completed BLOCKED (not failed checks): Vercel public-key hydration and verification-environment hydration passed; contract-manifest, schema-drift, RPC-signatures, edge-functions, governance-schema, dependency-audit, typecheck, lint, unit-tests and build all passed.
- The security launch audit remained BLOCKED because the workflow checkout used the default shallow history (`fetch-depth: 1`), while `historical_secret_scan()` explicitly refuses to certify a shallow repository. This is a workflow configuration defect, not evidence of a discovered secret. The audit's separate WARN controls remain unresolved and must not be waived.
- Corrected `.github/workflows/avenize-control-plane.yml` to use `fetch-depth: 0` for the complete reachable Git history. Commit `227974791c6ba708ba9a84d8e5df7e7ddf605fbc` on `fix/link-entities-null-role-claim-guard-20261229`.
- Production certification and production E2E remain intentionally BLOCKED because they require temporary River Ways platform-admin identity provisioning or production record writes/checkout initialization. They were not enabled. No production mutation occurred.
- Next exact-head check must confirm the full-history secret scan now completes; it will still be BLOCKED by the independently unresolved effective-RLS, route authorization, tenant-isolation, mass-assignment/input-validation, native auth-rate-limit and bot-protection evidence gaps. Keep PR #1206 draft/unmerged and production NO-GO.


### 2026-12-30 — selective payment-entitlement and trigger-fixture reconciliation

- Integration #1164 exact head `d5365cc007b1ef07741c015d4505a1d59cc38887` completed CI with 1,421 unit tests / 154 files passed, Python Security and Manifest Tests passed, typecheck/lint passed, and cross-module migration-test passed. The full CI run still failed at the atomic provider payment settlement runtime.
- Root cause confirmed in PostgreSQL logs: `sync_entitlement_from_subscription()` inserts the canonical `business_id, plan, features, updated_at` row, but the legacy scalar `business_entitlements.feature` column is still NOT NULL. This is a schema-contract collision; the production trigger is not to be weakened.
- A second independent defect in `tests/database/09_trigger_field_resolution.sql` used payment status `completed`, rejected by the actual `payments_status_check`. Corrected only the fixture to the schema-supported `successful`; the database constraint remains unchanged.
- Schema Drift `contract-manifest` and Operationalization both found generated contract drift limited to `rpc-manifest.json` and `production_contract.json`, adding the canonical `settle_provider_payment` RPC entry. No security downgrade was observed in the selective diff.
- Opened draft PR #1209: https://github.com/River-Ways/fabric/pull/1209, branch `fix/integration-payment-trigger-contracts-20261230`, head `bc538d10802ef9bdd4f56b75ed309969cde2c337`, based exactly on integration SHA `d5365cc007b1ef07741c015d4505a1d59cc38887`. Five files changed: forward-only entitlement compatibility migration, payment runtime contract/fixture, trigger test fixture, and two generated manifests. It selectively reconciles the reviewed #1207 change; #1207 remains open and untouched.
- Exact-head PR checks for #1209 are queued: CI run `52705117021`, Schema Drift `52705117023`, Brand Constitution `52705117073`. No verification pass is claimed yet.
- #1209 remains draft/unmerged. Fresh migration replay, atomic Paystack/Paddle settlement matrix, trigger field-resolution, generated-contract freshness and exact-head security checks must pass before integration. Production remains NO-GO; no production migration, live payment, customer data, secrets, DNS, production deployment or paid plan action occurred.

### 2026-12-30 — critical edge-function validation regression coverage expanded

- Extended `tests/security/edge-request-validation.test.ts` with explicit source-contract assertions for export-business-data, portal-invitation-send, campaign-send, paddle-checkout and subscription-management.
- The assertions pin strict JSON parsing, endpoint-specific field allowlists, explicit export business-membership verification and export authorization, invitation membership against the invitation's business, campaign and recipient business scoping, owner/admin billing authorization, and server-controlled provider/catalog pricing.
- Commits: `21970814e1746edadb856ed26e22122bec518f4b` (initial test coverage), `2373449888cd8c82c014fd4309a4145bc8fa1335` (corrected Paddle pricing assertion to its actual `pricing_tiers`/catalog-cent validation).
- This is regression coverage for protections already present in those handlers; it does not establish complete route coverage or independently certify runtime authorization. Exact-head test execution remains pending.
- Control Plane run `52705062352` for workflow commit `227974791c6ba708ba9a84d8e5df7e7ddf605fbc` was cancelled when the branch received subsequent commits. Its cancelled job was explicitly re-run; the rerun is now IN_PROGRESS at Control Plane step 9 after all setup, npm install, Vercel API public-key retrieval and public verification-environment hydration steps passed. The rerun SHA is still the earlier workflow-fix commit, not the latest PR head. It predates the edge-test commits and therefore cannot certify them.


### 2026-12-30 — PR #1209 verification update

- Exact correction head: `bc538d10802ef9bdd4f56b75ed309969cde2c337`; PR #1209 remains draft, open, mergeable, and 5 commits ahead / 0 behind its integration base `d5365cc007b1ef07741c015d4505a1d59cc38887`.
- Schema Drift Check: all 8 jobs passed, including schema-drift, contract-manifest, design-constitution, dead-ui, pricing-constitution, migration-test, shadowed-columns and governance.
- CI exact-head jobs passed: Schema Drift Check, Type Check, Python Security and Manifest Tests, Agent Harness, Session Lifecycle Contract, UI/UX Constitution, Lint, Design Constitution, Anti-Slop Release Gate and Localization Catalog Gate.
- Still running at latest poll: UX Gate, Unit Tests and Migrations Apply Clean. Edge Functions Type Check and UI Contract were queued. These are not yet passes.
- No source changes made while critical migration and unit suites are running; avoid moving the tested SHA unnecessarily.
- PR #1209 remains unmerged pending all exact-head checks, including fresh database replay and atomic payment settlement matrix. Production remains NO-GO.

### 2026-12-30 — production RLS/grant inventory: residual anonymous table ACLs

- Read-only inspection of production Supabase project `kgsgqvatyleetyquffya` (Postgres 17.6.1.155) found RLS enabled on all 540 public tables/partitioned tables and eight public views. All eight inspected views have `security_invoker=true`; authenticated has SELECT and anon has none on those views.
- Anonymous table privilege inventory returned only four public tables: `appointments` and `services` have SELECT only (consistent with legacy direct-public access but contrary to the newer test contract); `businesses` and `user_xp` retain direct ACLs for anon including SELECT/INSERT/DELETE/TRUNCATE/REFERENCES/TRIGGER, with UPDATE also on `user_xp`. ACL expansion confirmed these are direct grants to role `anon`, not inherited from PUBLIC.
- RLS policies currently constrain `businesses` through `get_current_staff()` and `user_xp` through `auth.uid()`; anon does not satisfy those authenticated identity predicates. However, TRUNCATE is not governed by RLS, so the direct TRUNCATE grants are an unnecessary high-risk privilege. No exploit through PostgREST was demonstrated; record this as excessive production ACLs, not as proven remote table destruction.
- Existing regression test `tests/database/45_public_booking_surface_lockdown.sql` already expects no direct anon table privileges on appointments, businesses, clients, services, staff and user_xp, while preserving the three narrow public booking RPCs and authenticated user_xp CRUD. The production inventory contradicts that test contract; the migration to make it true is missing/not applied.
- Proposed forward-only migration intent (not applied): revoke all table privileges from anon on the six tables above; revoke TRUNCATE/REFERENCES/TRIGGER from authenticated on `businesses` and `user_xp` while preserving authenticated CRUD; preserve explicit public booking RPC grants and authenticated user_xp CRUD. Re-verify effective ACLs and run test 45 plus public-booking positive controls.
- No production DDL or data changes were made. Staging project `dirvyyngmsmphtgvkjoh` currently has neither `businesses` nor `user_xp`, so it cannot validate this schema patch. The local Supabase CLI is not installed and the attempted npx invocation timed out; migration-file generation remains blocked rather than bypassing the repository's migration workflow. Do not apply to production without the normal migration/review path and explicit release approval.

### 2026-12-30 — expanded database privilege regression guard

- Extended `tests/database/45_public_booking_surface_lockdown.sql` to assert that `authenticated` has no TRUNCATE, REFERENCES or TRIGGER privileges on `businesses` and `user_xp`, while its existing user_xp CRUD-positive control remains.
- Commit `28e82a143351ab9d6b781081a095a84a609a65c7` on PR #1206 branch. This intentionally exposes the live grant drift as a failing assertion until the corrective migration exists; it is not a passing test or a closed control.
- Current branch head is now `28e82a143351ab9d6b781081a095a84a609a65c7`; PR #1206 remains OPEN/DRAFT/UNMERGED. The active Control Plane rerun `52705062352` is still testing the earlier workflow-fix SHA `227974791c6ba708ba9a84d8e5df7e7ddf605fbc`, not this head.


### 2026-12-30 — atomic provider settlement implementation on integration

- Master integration PR #1164 is open/draft at exact head `dafb5441fa8870a7ad6045fdf574ed23e9084c30`, base `main` at `ee853666ec98fde08273db0f83dad35f6829b227`.
- Routed Paystack webhook, browser verification, manual reconciliation and scheduled reconciliation success paths through the single PostgreSQL `settle_provider_payment` transaction. Paddle transaction-completed events use the same RPC. Source readback confirms no direct subscription-receipt/accounting-payment inserts or direct successful-ledger updates remain in these five success paths.
- Added tenant/plan binding to the payment ledger. Paddle settlement requires matching transaction ID, subscription ID and customer ID; lifecycle changes match both provider subscription and customer identifiers before update.
- Paddle checkout persists its server-derived catalog amount and provider transaction reference before returning the checkout URL. Gross provider amount and expected ledger amount are kept distinct; canonical accounting, invoice and subscription receipt values use the expected amount.
- Added/extended `tests/database/21_atomic_provider_payment_settlement.sql`, `tests/database/22_atomic_provider_payment_settlement_runtime.sql` and `scripts/security/audit-payment-entrypoints.mjs`. Corrected the Paddle runtime fixture to supply the newly enforced transaction identity. Manual source-readback review: 23/23 focused assertions passed. This is source evidence only, not executed CI or database proof.
- Current exact-head CI run `52706218683`: Schema Drift Check and Session Lifecycle Contract passed; 13 other jobs were queued at latest poll, including Migrations Apply Clean, Edge Functions Type Check, Unit Tests, Lint, UX and Build dependencies. Schema Drift run `52706218624`: pricing-constitution passed; schema-drift in progress; migration-test and contract-manifest queued. Launch Security, Acquisition Readiness, CodeQL and Operationalization were still in progress. No push-triggered workflow run was returned.
- No manual workflow dispatch, production migration, production database write, live charge/refund, customer-data change, secret/DNS change, production deployment or paid Vercel upgrade occurred.
- **Stage:** implementation and source readback complete; exact-head CI/database verification pending; independent review pending; not certified/released. PR #1164 remains draft. Production and Ads Gate remain NO-GO.


### 2026-12-30 — production ACL evidence and public-table privilege remediation

- Read-only production Supabase inspection (PostgreSQL 17.6.1) confirmed 498 applied migrations, latest `20261225210000 refund_integrity`. The pending source migration `20261227000100_public_booking_rpc_lockdown.sql` and atomic payment migration `20261228210000_atomic_provider_payment_settlement.sql` are not applied. No production DDL/data change was made.
- Effective public-table privilege inventory identified direct ACLs granted by `postgres`: anon holds TRUNCATE, REFERENCES, TRIGGER and PostgreSQL 17 MAINTAIN on `businesses` and `user_xp`; authenticated holds the same excess structural privileges on `business_branding`, `businesses`, `staff` and `user_xp`.
- Extended the pending `20261227000100_public_booking_rpc_lockdown.sql` migration to revoke authenticated TRUNCATE/REFERENCES/TRIGGER on those four tables, and conditionally revoke PostgreSQL 17 MAINTAIN while remaining compatible with the PostgreSQL 15 CI service. Existing authenticated CRUD and the `user_xp` owner-scoped policy are retained. Existing anonymous `REVOKE ALL` remains.
- Ported and extended `tests/database/45_public_booking_surface_lockdown.sql` to cover all four authenticated tables, PostgreSQL 17 MAINTAIN, anonymous table lockdown, and authenticated user_xp CRUD positive control. Added the test to `.github/workflows/ci.yml`.
- Focused source readback checks passed 10/10; no local Postgres/Supabase CLI is available in this execution environment, so runtime SQL verification is delegated to the exact-head CI migration replay. The test has not yet passed.
- Exact-head #1164 head: `03d1e043f6b4901e893c1d706cb62254b0d1b8d8`. CI run `52707103938`: UI/UX Constitution and Lint in progress, other jobs queued including Migrations Apply Clean. Schema Drift run `52707104013` queued. Launch Security, Acquisition Readiness and Operationalization have not yet produced final results for this head.
- **Stage:** source implementation/readback complete; exact-head database replay and test pending; independent review pending; not certified or released. Production remains NO-GO.


### 2026-12-30 — PR #1209 exact-head verification advanced

- Exact tested head remains `bc538d10802ef9bdd4f56b75ed309969cde2c337` on `fix/integration-payment-trigger-contracts-20261230`, based on integration SHA `d5365cc007b1ef07741c015d4505a1d59cc38887`.
- CI run `52705117021`: all completed jobs passed, including clean migration replay, cross-tenant RLS/security regression suite, atomic provider payment settlement runtime, trigger field-resolution, Edge Functions type check, UI contract, UX Gate, unit tests, TypeScript, lint, build, agent harness, session lifecycle, design/UI constitution, localization and Python security/manifest checks.
- Schema Drift run `52705117023`: 8/8 checks passed. Brand Constitution run `52705117073`: passed.
- One CI job remains in progress: E2E Tests (Playwright), currently installing browsers; Playwright test execution has not yet started. Therefore exact-head CI is NOT YET COMPLETE.
- PR #1209 remains OPEN / DRAFT / UNMERGED. Current PR API response reports mergeable=false while E2E is still running; do not treat this as a merge approval.
- No production migration, live payment, customer-data change, secret disclosure, DNS change, production deployment or paid Vercel plan action occurred. Production remains NO-GO.


## Continuation update — 2026-12-30: exact-head verification and Vercel/Cloudflare delivery state

- Integration PR #1164 current head: `a1515e959dcb54e4d7258c7110ff831b89c7e49a`, base `main` at `ee853666ec98fde08273db0f83dad35f6829b227`. PR remains open/draft; no production deployment or database mutation was performed.
- The prior exact head `1f508d718fe61355616d2d7c7f157d2468865242` passed the complete `Migrations Apply Clean` job: every migration applied; RLS attack suite, cross-module authorization, money-table lockdown, pre-auth lockout, RPC claim guards, public RPC lockdown, payment E2E, atomic settlement contract/runtime, security event isolation, trigger resolution, notifications, export context, multi-user journeys, column-writer runtime, and public-booking/table-privilege boundary all passed. The newer head adds only acquisition workflow orchestration; a fresh CI run is underway.
- Exact-head `a1515e...` CI run `52707712850`: Session Lifecycle, Schema Drift, Python Security/Manifest Tests, Design Constitution, Lint and UI/UX Constitution passed; Unit Tests, UI Contract and UX Gate were in progress; Migrations Apply Clean and other remaining jobs were queued at latest poll. Operationalization run `52707712781` passed typecheck, lint, build and unit tests.
- Fixed a real acquisition-gate race: `ADS_CI_EVIDENCE` was never supplied, so the exact-head CI check always appeared blocked. `.github/workflows/acquisition-readiness.yml` now waits for the exact commit's CI workflow and passes PASS/FAIL/BLOCKED evidence into `scripts/ads-readiness-gate.mjs`. The new exact-head acquisition run `52707713141` is currently waiting for CI; its gate result is not yet known.
- Exact-head launch security still fails honestly: dependency audit found 0 production vulnerabilities and secret scan passed, but the 20-point audit reports seven WARN controls (effective RLS/grants, route-by-route server authorization, tenant/object isolation, mass-assignment allowlists, native auth throttling, mandatory bot protection and strict input validation). ASAL-5 static/typecheck/lint/security contract checks passed; production security probe remains blocked by Cloudflare Managed Challenge HTTP 403 on the public home, security page and app route.
- Vercel team `Apped` is on Hobby. Project `fabric` has `avenize.com` and `app.avenize.com` attached and verified. Its current production deployment is READY from main commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`; the integration branch has a READY Preview at commit `d23787adc3bb074b67b1177bb283ddaab3a2c126`. Current head's latest commit only changes a GitHub workflow, so no new runtime Preview is expected yet.
- DNS for both public domains currently resolves through Cloudflare proxy IPs and Cloudflare nameservers; TLS is valid through 2027-02-12. The Cloudflare Worker remains the current production serving layer. Vercel domains being verified does not mean production has been cut over: `vercel.json` still disables main Git deployment and `package.json`'s `deploy` script still targets Cloudflare. No DNS/domain change, Worker route change, Vercel production deployment, or paid plan upgrade was made. A Vercel production cutover remains a separate release decision requiring explicit approval.
- Read-only production Supabase inspection confirms `business_entitlements.feature` is already nullable in production; the new `20261229220000_canonical_business_entitlements_schema.sql` migration is an idempotent fresh-migration-chain compatibility fix, not a production repair.
- **Status:** payment/DB changes have strong clean-database evidence on the prior exact head; latest full CI still running; launch security and production HTTP verification remain NO-GO; no certification/release.

### 2026-12-30 — core-table anonymous ACL closure authored (not applied)

- Added forward-only privilege migration `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_close_anonymous_core_table_acl_and_client_maintenance.sql` (91 leading z characters; sorts after the current 90-z final migration). Commit `fb53eb9ad018b37d98dd32f8f6357e79e825e706`.
- Migration revokes all direct anon table privileges on appointments, businesses, clients, services, staff and user_xp; removes authenticated TRUNCATE/REFERENCES/TRIGGER/MAINTAIN on businesses and user_xp; preserves authenticated user_xp SELECT/INSERT/UPDATE/DELETE and the three explicit anonymous public-booking RPC grants. It has post-change catalog assertions and does not touch rows, RLS policies, service_role privileges or customer data.
- An earlier identical ACL migration was also authored with 65 leading z characters in commit `dd89fc55e69276c10b75a09090696aef9a042fd4`; a later 91-z final-order migration is retained so the closure runs after the existing 90-z migration. Both are idempotent privilege revocations/assertions; no later existing migration grants these table privileges. Review duplicate migration cleanup before release if repository deletion tooling becomes available.
- Extended `tests/database/45_public_booking_surface_lockdown.sql` to reject authenticated MAINTAIN privileges as well as TRUNCATE/REFERENCES/TRIGGER on businesses and user_xp. Commit `9ca50b305dd8590c93c897c3e74ac9f3da4ac7d6`.
- Production ACL inventory established the direct ACLs and confirmed authenticated user_xp CRUD should remain. No migration was applied to production. Staging lacks these tables and is not a valid schema test target. SQL runtime validation remains pending.
- Latest PR #1206 head: `fb53eb9ad018b37d98dd32f8f6357e79e825e706`, OPEN/DRAFT/UNMERGED. Cloudflare Workers build checks failed on latest commit; Vercel status remains rate-limited for 24 hours. GitHub Actions Control Plane run `52708175961` was queued on earlier SHA `9ca50b3...`; no exact-head Control Plane result exists yet. Do not count either provider check as successful validation of this migration.
- Earlier rerun `52705062352` / job `163114567632` was cancelled while Control Plane step was running; it did not produce a terminal result. Its setup, npm ci, Vercel public-key hydration and public verification-env hydration had passed.

### 2026-12-30 — ACL migration placed on the authoritative PR branch; exact-head CI started

- Correction to the preceding ACL entry: commits `dd89fc5...` / `fb53eb9...` were authored on the separate branch `fix/link-entities-null-role-claim-20261229`, not PR #1206's `...-guard` branch. Preserve that separate branch; do not treat those commits as part of PR #1206.
- Re-authored the final-order ACL migration directly on PR #1206's authoritative branch `fix/link-entities-null-role-claim-guard-20261229`. Commit `e2c85ba3a220c68c87437e8627c4fc1d2caf2ce3`. It has 91 leading z characters, later than the existing 90-z migration, and closes direct anon table ACLs on appointments/businesses/clients/services/staff/user_xp; removes authenticated MAINTAIN/TRUNCATE/REFERENCES/TRIGGER on businesses/user_xp; preserves authenticated user_xp CRUD and three anonymous public booking RPCs. Post-migration assertions included. No production apply.
- PR #1206 now points to exact head `e2c85ba3a220c68c87437e8627c4fc1d2caf2ce3`, still OPEN/DRAFT/UNMERGED.
- Exact-head Control Plane workflow run `52708933754` was created for this SHA and is currently PENDING. Vercel remains rate-limited and Cloudflare Workers builds are failing; those provider checks do not constitute migration validation.
- SQL runtime validation is pending; no local Supabase CLI and staging project has no matching core tables. Production ACL inspection remains read-only. Do not deploy or certify until migration and database test 45 execute against a schema-equivalent disposable database and live migration rollout is separately authorized.


### 2026-12-30 — platform-admin source-of-authority reconciliation

- Read-only production inspection of project `kgsgqvatyleetyquffya`: migration ledger contains 498 applied entries, latest `20261225210000`. The current integration branch migration `20261228231735_staff_identity_scope_guard.sql` is not present in the production ledger. Production's deployed `public.is_platform_admin()` still checks the legacy `public.platform_admins` email table; the active River Ways roster is in `platform.riverways_admins` and contains one active record. The legacy table has no record that maps to an auth user or active staff row. This explains the production/helper mismatch: the corrected source migration exists, but has not been applied. No production write or migration was run.
- The branch migration already makes `is_platform_admin()` delegate to `is_riverways_admin()`, revokes PUBLIC/anon execution, and removes client grants on the legacy allowlist table. Added regression coverage in `tests/database/18_service_role_rpc_claim_guards.sql` (commit `d4673bf82b4513833f33d0bd1fa4debdf6476537`) to assert active River Ways roster member = platform admin, inactive roster member = false, ordinary customer = false, and anon cannot execute the helper. The test runs inside the existing transaction/ROLLBACK fixture and does not touch production data.
- PR #1164 exact head is now `d4673bf82b4513833f33d0bd1fa4debdf6476537`. Fresh CI, Schema Drift, Chain Verification, Operationalization, security and preview runs have been queued for this SHA. No results are inherited from prior heads. Production migration application remains a separate controlled release step; do not apply automatically.


### 2026-12-30 — exact-head checks after platform-admin regression test

- PR #1164 head `d4673bf82b4513833f33d0bd1fa4debdf6476537`: Schema Drift `shadowed-columns` and `schema-drift` passed. Dead UI, design/pricing constitution, migration replay and contract-manifest jobs are queued; CI jobs and Chain Verification are queued; Operationalization is in progress after npm install, source hardening, manifest regeneration and typecheck succeeded, currently running lint. No final exact-head certification yet.
- PR #1206 current head `e2c85ba3a220c68c87437e8627c4fc1d2caf2ce3`: Vercel status reports failure due to build-rate-limit (upgrade-to-Pro prompt). No retry or paid upgrade was initiated. A fresh push-triggered Avenize Control Plane run `52708933754` is queued. Its prior head is not considered verified.


### 2026-12-30 — operationalization rerun passes on platform-admin test head

- On #1164 exact head `d4673bf82b4513833f33d0bd1fa4debdf6476537`, Operationalization run 52709049943 / job 163126483946 completed SUCCESS. It passed typecheck, lint, build, **1,421 unit tests across 154 files**, generated committed contract/governance artifacts with no uncommitted diff, and passed the clean-tree rejection guard. The new SQL regression test is part of the migration/database suite and is still awaiting its exact-head migration replay.
- Control Plane run 52708933754 for #1206 head `e2c85ba3a220c68c87437e8627c4fc1d2caf2ce3` passed npm ci and is hydrating the public production key from Vercel API; the actual Control Plane check has not started yet. Vercel preview status remains blocked by provider build-rate-limit; no deployment retry or paid plan change was made.


### 2026-12-30 — payment contract correction superseded into master integration; platform roster authority defect found and fixed in source

- PR #1209 exact-head CI run `52705117021` completed SUCCESS: 17/17 jobs, including Playwright E2E; Schema Drift `52705117023` passed 8/8; Brand Constitution `52705117073` passed. Exact tested SHA: `bc538d10802ef9bdd4f56b75ed309969cde2c337`.
- Integration branch subsequently advanced from #1209's base `d5365cc007b1ef07741c015d4505a1d59cc38887` to `d4673bf82b4513833f33d0bd1fa4debdf6476537` (16 commits ahead). Direct blob comparison confirms the entitlement migration, both generated manifests, and trigger fixture correction are already present byte-for-byte on the integration head; the atomic settlement runtime test contains the same assertions with only whitespace differences. Therefore #1209 is now superseded by the master integration branch; keep its PR/branch open as historical evidence and do not merge it.
- The newer integration-head verification uncovered a real defect in the platform-admin roster test: `is_platform_admin()` delegated to `is_riverways_admin()`, but the latter still queried the legacy `public.riverways_admins` email allowlist while the protected control-plane roster is `platform.riverways_admins(user_id, active)`. The test correctly exposed the authority-source mismatch. Exact failure: `active River Ways roster member was not recognized as platform admin` in CI run `52709049676` / migration job `163126486843` and Schema Drift run `52709049764` / job `163126483159`.
- Implemented forward-only migration `supabase/migrations/20261230200000_platform_roster_authority_closure.sql` (commit `23c7181ec8e5cf55a817c5673d9cff0631f401fe`): `is_riverways_admin()` now reads only the protected platform roster by `auth.uid()` and active state, uses an empty search path, is SECURITY DEFINER, and fails closed if the subject or roster is absent. Grants are limited to authenticated/service_role; anon/PUBLIC revoked.
- Expanded `tests/database/18_service_role_rpc_claim_guards.sql` to assert direct helper and delegated platform-admin behavior for active roster member, inactive roster member, and ordinary customer, plus anon execution denial. Commit `6559be1143f67a59408e62dad913a46e45507c51`.
- New authoritative integration head: `6559be1143f67a59408e62dad913a46e45507c51`, PR #1164. Exact-head checks started: CI run `52732990552`, Schema Drift run `52732990260`, Operationalization run `52732990220`; at register time CI and Schema Drift are queued, Operationalization is in progress. No pass is inferred from the prior head.
- Other #1164 head `d4673bf...` results: Operationalization passed (run `52709049943`); CI failed only at the platform-roster regression in migration replay (other completed CI jobs passed); Schema Drift failed only at the same migration-test job. Launch Security failed because its static audit still reports WARN-level gaps; ASAL-5 and Acquisition Readiness remain blocked by Cloudflare Managed Challenge HTTP 403 and absent real production payment lifecycle evidence. Free Security Certification reports 150 historical Gitleaks findings (current-tree secret scan reports none); artifact triage is still required. MobSF also flags the Android manifest minimum SDK. Semgrep itself reports 0 findings; its wrapper fails on static audit WARNs.
- No production migration, customer data, payment, secret, DNS, deployment, or paid-plan action occurred. Production remains NO-GO.


### 2026-12-30 — platform-admin authority and MFA regression correction

- Exact-head migration replay on prior PR #1164 head `d4673bf82b4513833f33d0bd1fa4debdf6476537` exposed a real mismatch in the newly added regression test: `is_platform_admin()` delegated to the old `public.is_riverways_admin()` email allowlist, while the authoritative production roster is `platform.riverways_admins(user_id, active, mfa_required)`. The test correctly failed; this was not a test-fixture problem. The prior assumption that simple delegation was sufficient is superseded.
- Read-only production catalog inspection confirmed the protected roster columns are `user_id uuid`, `active boolean`, `mfa_required boolean` (default true), `created_at`, and `updated_at`. No production mutation was made.
- Corrected the integration migration `20261228231735_staff_identity_scope_guard.sql`: `public.is_riverways_admin()` now checks the active protected user-ID roster and enforces AAL2 whenever `mfa_required` is true; `is_platform_admin()` delegates to that canonical helper. Both helpers revoke PUBLIC/anon execution and grant only authenticated/service-role execution. The legacy public email allowlist is no longer an authority source.
- Extended `tests/database/18_service_role_rpc_claim_guards.sql` to verify AAL1 denial for an MFA-required roster member, AAL2 acceptance, inactive-roster denial, ordinary-customer denial, and anon execution denial for both helpers. Test remains transactional and rolls back.
- Changes landed on integration branch; PR #1164 latest observed head is `c20fcaad2ef841d68d6043f04971b3bbc2908e45`. Fresh exact-head CI was queued/in progress at last poll. The earlier migration test failure at `18_service_role_rpc_claim_guards.sql:174` is the specific failure being corrected; no passing rerun is claimed yet.
- PR #1164 prior-head evidence remains: typecheck/lint/build/unit suite (1,421 tests / 154 files), operationalization, fresh migration-chain replay and security invariants passed; the service-role claim guard test failed before this correction. Schema Drift's schema-drift, shadowed-columns, dead-ui, design/pricing constitution, contract-manifest and governance checks passed; its migration-test failed on the same regression test.
- PR #1206 Control Plane run `52708933754` completed FAIL after public-key and production verification environment hydration succeeded. Its report: contract manifest, schema drift, RPC signatures, edge functions (22 tests), governance schema (9/9), dependency audit (0 vulnerabilities), typecheck and lint passed; security-launch-audit failed on unresolved WARNs (mass-assignment/field tampering, native auth throttling, bot protection, and complete input validation). Production E2E and production certification correctly remained BLOCKED because explicit opt-ins were false. No production opt-in was run.
- Next priority: rerun full exact-head migration replay/security tests on the latest #1164 head; independently inspect the new helper's AAL2 behavior and ACLs; then work through the concrete security-launch-audit WARNs with route-level evidence. Keep production migration, production E2E/certification, billing, DNS and release actions gated. Vercel Hobby rate-limit remains an external Preview blocker; no paid upgrade or repeated deployment retry.


### 2026-12-30 — current-head regression diagnosis and platform-admin authority correction

- Current #1164 head before the latest correction, `d4673bf82b4513833f33d0bd1fa4debdf6476537`, failed fresh migration replay and Schema Drift only at the new platform-admin assertion: `active River Ways roster member was not recognized as platform admin`. Root cause: `public.is_platform_admin()` still referenced the legacy email allowlist, while the canonical control-plane authority is `public.is_riverways_admin()` backed by `platform.riverways_admins(user_id, active, mfa_required)`.
- Corrected migration ordering and delegation: removed the premature alias migration `20261230104000_platform_admin_roster_authority.sql`; amended `20261230200000_platform_roster_authority_closure.sql` to define `public.is_platform_admin()` only after the no-argument canonical `public.is_riverways_admin()` helper is created. The application-facing helper now delegates to the protected roster, and PUBLIC/anon execution is revoked; authenticated execution is retained.
- Exact commits: `af36415cb4ad6e87bddab1870025b7838999ce91` introduced the premature alias; `abf4567e6d056365a7cf64d1ca4770932187da40` removed it; `b9cf301f0e5348819917476be8f3f506a83af23f` amended the final-order closure migration. This is source implementation only; clean replay and test 18 must pass on the new exact head.
- The failed #1164 head `d4673bf...` also showed: typecheck, unit tests, lint, localization, UI/UX constitution, UX gate, schema-drift checks other than migration replay, and Operationalization passed; migration replay failed at the platform-admin regression; acquisition readiness correctly returned NO-GO because exact-head CI failed; launch security retained WARN findings; ASAL-5 live probe failed on Cloudflare Managed Challenge; Free Security Certification found 150 historical Gitleaks matches and MobSF flagged client-side admin UI guards. These are not suppressed or reclassified as passes.
- Latest #1164 head is `b9cf301f0e5348819917476be8f3f506a83af23f`. Fresh exact-head CI, Schema Drift, Chain Verification, Launch Security, ASAL-5, Acquisition Readiness and other checks have started (CI run `52733615222`; Schema Drift `52733615349`; Chain Verification `52733615500`; Launch Security `52733615346`; ASAL-5 `52733615484`; Acquisition Readiness `52733615471`). No result is inferred yet.
- No production migration, customer data, live payment, secret, DNS, deployment, or paid-plan action occurred. PR #1164 remains draft/unmerged; production remains NO-GO.


### 2026-12-30 — migration-history cleanup and forward-only authority fix

- Follow-up reconciliation found that the integration branch now contains a dedicated forward migration, `20261230200000_platform_roster_authority_closure.sql` (recorded earlier in this register), which owns the canonical protected-roster helper and AAL2 policy. To avoid maintaining the same function definition in two migrations, the temporary duplicate helper definition added to the older `20261228231735_staff_identity_scope_guard.sql` was removed in commit `d61a0a7b0959b34e3f49dcdbb921a2f862e7e718`. That older migration retains only the application-facing `is_platform_admin()` delegation; the later forward migration installs the authoritative implementation.
- The transactional database regression now tests AAL1 denial/AAL2 acceptance, inactive-roster denial, ordinary-customer denial, and anon privilege denial. The relevant test content is present on the integration branch, but no successful exact-head replay has yet been observed after this reconciliation.
- PR #1164 exact head at this update: `d61a0a7b0959b34e3f49dcdbb921a2f862e7e718`. Earlier runs were cancelled as the branch advanced; treat all earlier checks as historical evidence only and wait for this exact head's CI, migration replay, security, and operationalization results.


### 2026-12-30 — migration ordering refinement and latest exact-head restart

- Follow-up commit `d61a0a7b0959b34e3f49dcdbb921a2f862e7e718` removes the premature duplicate definition of `public.is_platform_admin()` from `20261228231735_staff_identity_scope_guard.sql`. The platform-roster authority implementation is retained in the forward migration `20261230200000_platform_roster_authority_closure.sql`, where `public.is_riverways_admin()` is defined first and the compatible `public.is_platform_admin()` wrapper delegates to that no-argument helper. This preserves migration history and avoids replaying a helper before its dependency exists.
- Latest integration head: `d61a0a7b0959b34e3f49dcdbb921a2f862e7e718`, PR #1164. Fresh exact-head CI run `52733728318`, Schema Drift `52733728278`, Chain Verification `52733728293`, Launch Security `52733728401`, ASAL-5 `52733728277`, Acquisition Readiness `52733728393`, and other gates have started/queued. The previous head's runs were cancelled by the new commit and are not evidence for this head.
- The previous exact-head failure remains confirmed: migration replay stopped at test 18's active-roster assertion. The fix is now isolated in the final-order forward migration; it is not yet verified until fresh migration replay and Schema Drift complete on `d61a0a7...`.
- No production migration, customer data, live payment, secret, DNS, deployment, or paid-plan action occurred. PR #1164 remains draft/unmerged; production remains NO-GO.


### 2026-12-30 — protected operator roster authority and MFA closure expanded

- The first roster-authority migration/test pair revealed that the existing broad RLS suite `tests/database/04_rls_attack_suite.sql` still seeded the retired public email allowlist as authoritative. That fixture was corrected rather than weakening the new authority model.
- Added CI-only fixture creation for `platform.riverways_admins(user_id, active, mfa_required, updated_at)`; production control-plane schema remains externally provisioned and is not created or modified by this test.
- The RLS attack suite now seeds the operator only in the protected user-ID roster, marks MFA required, presents AAL2 for the operator case, and proves a customer present in the legacy email allowlist is still denied. It also asserts anon cannot execute either authority helper. Commit `3e72e5dc3204c7ce49b5b152fbe756a6db2474dc`.
- Added MFA enforcement to `is_riverways_admin()`: when `mfa_required` is true, the caller must present `aal2`; AAL1 is denied. The service-role platform helper grant was explicitly preserved and asserted in the RPC guard test. Commits `c20fcaad2ef841d68d6043f04971b3bbc2908e45`, `3af2bcd38e052aec730b82de39e8fb39bf27a57e`, and `9114bc5e41e67584fee1982ce7fb8e69249868fa`.
- A concurrent branch commit `d61a0a7b0959b34e3f49dcdbb921a2f862e7e718` removed a duplicate helper definition from the earlier staff-scope migration so the new forward-only authority migration is the single final definition. Reviewed and retained; no destructive history changes.
- Current authoritative integration head at this register update: `9114bc5e41e67584fee1982ce7fb8e69249868fa`. Earlier exact-head workflow attempts were cancelled by subsequent commits to the same branch; none are counted as passing. Fresh exact-head CI, migration replay, Schema Drift, security and operationalization evidence is required for this latest SHA.
- Production remains unchanged. No production schema write, secret rotation, payment, customer-data, DNS, deployment or paid-plan action occurred.


### 2026-12-30 — platform-admin helper grant regression coverage and current head

- The platform-roster forward migration is now at `20261230200000_platform_roster_authority_closure.sql`. Follow-up commit `3af2bcd38e052aec730b82de39e8fb39bf27a57e` preserves both authenticated and `service_role` EXECUTE access to `public.is_platform_admin()`; the latter is required for trusted internal certification paths while PUBLIC/anon remain denied.
- Follow-up commit `9114bc5e41e67584fee1982ce7fb8e69249868fa` adds explicit test 18 assertions that `service_role` can execute both `public.is_riverways_admin()` and `public.is_platform_admin()`. This is a regression test, not a reason to grant access to browser roles.
- Latest integration head: `9114bc5e41e67584fee1982ce7fb8e69249868fa`. Fresh exact-head CI `52733946982`, Schema Drift `52733947179`, Chain Verification `52733946783`, Launch Security `52733946861`, ASAL-5 `52733946985`, Acquisition Readiness `52733947022`, and related checks are queued/in progress. Only Brand Constitution and Standalone Feature Completeness had completed successfully at the latest poll. Earlier runs were cancelled by subsequent commits and do not validate this head.
- Next closure point: obtain fresh migration replay and Schema Drift results for test 18, then resolve any exact-head regression without weakening authorization assertions. Production remains NO-GO; no production migration or deployment, DNS change, payment, customer-data mutation, secret disclosure or paid plan action occurred.


### 2026-12-30 — read-only production RLS/view-boundary inventory

- Read-only production catalog inventory for project `kgsgqvatyleetyquffya` returned 548 public relations. No anon-granted relation was found without RLS. The eight authenticated-granted relations without relation-level RLS were all views, not base tables.
- Inspected all eight views: each is configured with `security_invoker=true`; `approval_requests` additionally has `security_barrier=true`. Every referenced underlying base table has RLS enabled. The tenant-facing views reference RLS-protected approvals/staff, deals/invoices/contacts/activities/entity_freshness; business-OS contract metadata views reference RLS-enabled metadata tables with explicit authenticated read policies. This narrows the generic RLS warning but does not close it: a full relation/policy inventory and adversarial route-level tests are still required.
- The policy inventory confirmed tenant-scoped `business_id` predicates on approvals, staff, activities, contacts, deals, invoices, and entity_freshness; business-OS metadata has explicit authenticated read policies, and journey-verification rows are membership-scoped. This is evidence for the inspected objects only, not a global certification.
- The Control Plane security-launch-audit remains FAIL because the static audit correctly refuses to infer complete RLS, route authorization, mass-assignment protection, native Supabase Auth throttling, Turnstile/CAPTCHA coverage, or strict input validation from marker presence. Do not suppress WARNs or convert them to PASS without authoritative evidence.
- No production writes were performed. Next: exact-head CI/migration replay on `9114bc5e41e67584fee1982ce7fb8e69249868fa`, then build a complete route/action-to-schema validation inventory and verify native Auth rate limits / bot protection settings before revisiting the security audit.


### 2026-12-30 — generated admin-RPC provenance reconciled

- Exact-head Operationalization on PR #1164 head `9114bc5e41e67584fee1982ce7fb8e69249868fa` passed typecheck, lint, build, and unit tests but failed its clean-tree guard because the RPC manifest and production contract still attributed `is_platform_admin` / `is_riverways_admin` to older migration files. The generated diff contained only those two provenance changes; no application source or schema drift was reported by that run.
- Reconciled `supabase/constitution/rpc-manifest.json` and `supabase/contract/production_contract.json` so both admin helpers point to `20261230200000_platform_roster_authority_closure.sql`. Commits: `fc9b288922238f4b73ca34524d9c2abc8d19fdd8` (RPC manifest) and `caf22e892dc6e76d2bc1c29aad4ac173d60550cb` (production contract).
- The accessible-name scanner's printed `FAIL: accessible-name debt GREW` line was the intentional negative-control test inserting a temporary unnamed icon button; the accessible-button test itself passed. It was not the Operationalization failure cause.
- Latest PR #1164 head after manifest reconciliation: `caf22e892dc6e76d2bc1c29aad4ac173d60550cb`. Fresh exact-head CI run `52734577137`, Schema Drift `52734576935`, Chain Verification `52734577153`, Operationalization `52734576975`, and other release/security gates are queued or in progress. Cloudflare PR Preview and Brand Constitution have completed success on this exact head; Agent Harness completed success; Dependency Review completed success. No database replay or certification pass is yet claimed for this head.
- Continue by validating the exact-head generated-manifest clean-tree result and migration test 18. Keep production migration and all production-mutating certification/E2E actions disabled pending explicit approval.


### 2026-12-30 — payment closeout fixture aligned with protected operator roster

- Fresh database migration-chain validation on PR #1164 head `caf22e892dc6e76d2bc1c29aad4ac173d60550cb` exposed a second legacy-fixture dependency: `tests/database/06_payment_e2e_closeout.sql` inserted its temporary admin only into `public.riverways_admins` (the retired email allowlist). The canonical helper correctly denied it, and the closeout test failed at line 128. This is expected after the authority-source correction, not a production authorization defect.
- Corrected the disposable test fixture in commit `081ce2dd6efaefc110b58bf8ae9cbcb73bf64ca9`: it now creates the minimal protected `platform.riverways_admins` test table when needed and grants the temporary fixture identity an active roster row with `mfa_required=false`. The separate test 18 continues to assert MFA-required AAL1 denial/AAL2 acceptance and service-role execution grants. No production data or roster was changed.
- Latest PR #1164 head: `081ce2dd6efaefc110b58bf8ae9cbcb73bf64ca9`. A new exact-head workflow result was not yet available at the time of this entry. Previous head `caf22e...` had schema-drift, shadowed-column and security-invariant checks pass; fresh migration replay failed only when the legacy fixture attempted the obsolete allowlist. Treat the corrected fixture as implemented, not yet verified.
- Next: wait for exact-head migration replay and test 18, then fix any remaining legacy fixture callers discovered by search. Do not reintroduce the public email allowlist as an authorization source.


### 2026-12-30 — protected roster authority correction verified on exact head

- PR #1164 exact head `081ce2dd6efaefc110b58bf8ae9cbcb73bf64ca9` now has successful fresh migration evidence:
  - Chain Verification run `52734949566`: fresh database migration chain PASS; security invariants PASS.
  - Schema Drift run `52734948988`: migration-test PASS, contract-manifest PASS, schema-drift PASS, shadowed-columns PASS, dead-ui PASS, design/pricing constitution PASS, governance PASS.
  - Operationalization run `52734948898`: SUCCESS, including typecheck, lint, build, unit suite and clean-tree guard.
  - CI run `52734948828`: anti-slop, schema drift, Python security/manifest, UI/UX constitution, lint, session lifecycle, agent harness, UI contract and edge-function typecheck PASS; Type Check, Unit Tests, UX Gate, Localization Catalog Gate and Migrations Apply Clean were still running at last poll.
- The successful database test logs explicitly show cross-tenant RLS groups PASS, active River Ways operator accepted by the authoritative admin gate, money-table write lockdown PASS, payment E2E closeout classifier/totals/production-metric exclusion/E2E funnel split PASS, security-event isolation PASS, reporting/requisition/timesheet/internal-writer guards PASS, event-bus duplicate processing PASS and cross-module journeys PASS. The migration-test job also completed successfully, including test 18's protected-roster/MFA/service-role assertions.
- Launch Security run `52734949334` still fails because `scripts/security_launch_audit.py` returns exit 2 for unresolved WARN controls (effective RLS inventory, route-level auth/tenant isolation/mass assignment/input validation, native Supabase Auth throttling, and bot protection). These are substantive evidence gaps; do not suppress WARNs or label them PASS.
- ASAL-5 remains blocked by Cloudflare Managed Challenge HTTP 403 on public and app URLs; automated checks cannot inspect production response headers. No Cloudflare challenge change was made.
- Production remains NO-GO. The protected-roster forward migration is verified on a fresh disposable database but is not applied to production; production E2E/certification, DNS, deployment, payments, customer data and billing remain unchanged.


### 2026-12-30 — mobile/security-certification findings triage

- Free Security Certification on exact integration head `081ce2dd6efaefc110b58bf8ae9cbcb73bf64ca9`:
  - TruffleHog verified/unknown scan PASS; CodeQL PASS; dependency review PASS; npm high/critical audit PASS; OpenSSF Scorecard PASS.
  - MobSFscan FAIL only on the Android minimum SDK ERROR: `android/variables.gradle` sets `minSdkVersion = 24` (Android 7), and the source manifest mirrors 24. MobSF's security baseline requires API 29 / Android 10+. This is a real security-vs-device-compatibility decision; raising to 29 excludes Android 7–9 from the native app, though the web app remains available. No minSdk change made pending product-owner direction.
  - MobSF also reports client-side role-gating warnings in `PrivacyRetentionSection.tsx`. Inspection confirms the corresponding write RPCs are SECURITY INVOKER, explicitly require an active `organization_memberships` row with `group_owner`/`group_admin`, and the three retention/hold/run tables have RLS enabled and FORCE RLS. The UI check is not the security boundary; keep the finding as a UI/assurance note, not a claimed authorization bypass.
  - Gitleaks reported 150 historical fingerprints across 86 commits. Triage to date identifies false-positive classes: scanner/test negative-control fixtures, GitHub references to public Supabase anon keys, public anon keys in old environment files, a placeholder Paystack key, migration SHA-256 checksums, analytics/storage identifiers, test UUIDs/invite tokens, and documented curl examples. Current tracked source has no privileged VITE secret assignment; the custom full-history scanner and TruffleHog pass. Gitleaks remains FAIL until an exact-fingerprint ignore baseline is committed and rerun; do not add broad path/rule suppressions.
  - Semgrep scanned 1,572 files / 412 rules with zero findings; its workflow wrapper still fails because the separate 20-point audit returns exit 2 on unresolved WARNs. No Semgrep finding is being suppressed.
- Current exact-head CI run `52734948828`: Type Check, Unit Tests, Lint, Migrations Apply Clean, Python Security/Manifest, UI/UX Constitution, Schema Drift, Session Lifecycle, Localization, Agent Harness, UI Contract, Edge Functions Type Check and Anti-Slop all PASS. UX Gate visual regression and Auth Launch Matrix were still running at last poll. Acquisition source gate was still waiting for exact-head evidence.
- No production mutation, Android release, deployment, or production certification action was performed.


### 2026-12-30 — exact-head CI and acquisition decision finalized

- PR #1164 head remains `081ce2dd6efaefc110b58bf8ae9cbcb73bf64ca9`. Exact-head CI run `52734948828` completed SUCCESS: typecheck, build, lint, unit tests, Playwright E2E, UX Gate (accessibility, keyboard, error messages, tap targets, empty states, visual regression, gap-fill modules, module gate and auth launch matrix), migration apply-clean, Python security/manifest, schema drift, UI/UX constitution, session lifecycle, localization, agent harness, UI contract and Edge Functions typecheck all pass.
- Exact-head Chain Verification `52734949566` PASS (fresh database migration chain + security invariants); Schema Drift `52734948988` PASS (all jobs); Operationalization `52734948898` PASS (clean-tree guard included). Performance, Store Readiness, Capability Foundation, Standalone Feature Completeness, Agent Harness, Brand Constitution, Cloudflare PR Preview, CodeQL and Dependency Review also pass.
- Acquisition Readiness run `52734948876` completed with decision `NO-GO: EXTERNAL EVIDENCE REQUIRED`, 12 PASS / 0 FAIL / 2 BLOCKED / 6 NOTE:
  1. Live Cloudflare HTTP verification is blocked by Cloudflare account challenge settings (Managed Challenge 403).
  2. A real production payment lifecycle and revenue attribution must be completed and independently verified.
  The gate itself works and correctly fails closed; no production transaction or Cloudflare challenge change was attempted.
- Other exact-head blockers: Launch Security `52734949334` and Adversarial Security Battery `52734949367` fail only because the 20-point audit returns exit 2 on unresolved WARNs; Semgrep itself scanned 1,572 files / 412 rules with zero findings. ASAL-5 `52734949421` is externally blocked by Cloudflare 403. Free Security Certification `52734948897` has Gitleaks historical false-positive findings and MobSF minSdk 24 ERROR. Mobile Native Build `52734949528` was cancelled; no signed mobile artifact is certified.
- Readiness distinction: engineering integration and web UX CI are now green at this head; product/customer acquisition and production release remain NO-GO until the external HTTP and real payment evidence are completed and security WARNs/minSdk decision are resolved. No production migration, payment, domain, deployment, secret, or customer-data change was made.


### 2026-12-30 — narrow historical Gitleaks allowlist added

- Reviewed the 150 Gitleaks findings from run `52734948897` across 86 commits. Categories were synthetic scanner/test fixtures, public Supabase anon-key references in historical workflow/env files, a documented placeholder Paystack key, SHA-256 migration checksums, analytics/storage identifiers, test UUID/invite tokens, and documentation examples. TruffleHog verified/unknown and the repository's custom full-history secret scanner passed; current tracked source has no privileged VITE secret assignment.
- Added `.gitleaks.toml` in commit `7b6c3db5eb8abee7f75ec73afe571d66fe436714`: 33 allowlist entries covering 87 exact historical commit/path pairs, each with `condition = "AND"`. No directory-wide, path-only, rule-wide, or current-head suppression. New commits and other paths remain subject to default Gitleaks detection.
- This is implemented but not yet verified; fresh Free Security Certification run `52738081595` is queued on exact head `7b6c3db5eb8abee7f75ec73afe571d66fe436714`. Do not mark Gitleaks cleared until the scan completes and the redacted report is checked for any new finding outside the exact allowlists.


### 2026-12-30 — privacy controls UI aligned to organization authority

- MobSF had flagged `PrivacyRetentionSection.tsx` because it used the business staff `owner/admin` role as a client-side visibility gate, while the actual write RPCs and RLS require an active organization membership with `group_owner`/`group_admin`.
- Updated the component to resolve the current user's own `organization_memberships` row for the business's organization, require `is_active=true` and a `group_owner`/`group_admin` role, and fail closed on missing/error states. The membership SELECT is protected by the production self-only policy (`user_id = auth.uid()`). Removed the misleading `isAdmin` flag and added explicit UI-handler guards; server-side RPC/RLS authorization remains authoritative.
- Added `src/lib/privacyAccess.ts` and `tests/frontend/privacyAccess.test.ts` to cover active group-owner/admin allow, inactive membership denial, business-role non-equivalence, and missing-state denial.
- Commits: helper `298da494489e7f0b30bd63a3d6a307c939cc5c3e`, component `009b398c0e3e2b97069199afe72eda978f815847`, tests `6f7149b113d1a1338ffde9f28a1324813161fcfb`. Latest PR #1164 head is `6f7149b113d1a1338ffde9f28a1324813161fcfb`; exact-head CI and MobSF reruns are queued/in progress. This is implemented, not yet verified.


### 2026-12-30 — Gitleaks config path made explicit

- Workflow inspection showed the Gitleaks container mounted the repository at `/repo` but did not set its working directory. To remove ambiguity about default config discovery, updated `.github/workflows/free-security-certification.yml` to pass `--config=/repo/.gitleaks.toml` explicitly.
- Workflow change commit: `c70874664425a0a95553fa4a9f885dd642f83da2`. Latest integration head is `c70874664425a0a95553fa4a9f885dd642f83da2`; the new run set was not yet visible at the time of this entry. The prior Gitleaks run was cancelled when the branch advanced and is not evidence.


### 2026-12-30 — privacy controls no-organization state preserved

- Final UI review found the new role gate would hide the existing “business not attached to a global organization” guidance because the unauthorized return preceded the missing-organization return. Reordered the render guards so the setup guidance remains visible when `organization_id` is absent, while unauthorized organization members still see no controls.
- Component correction commit: `f392accb59a90dbb2402ad540f58da8236478522`. Latest PR #1164 head is `f392accb59a90dbb2402ad540f58da8236478522`; exact-head CI, security certification and Gitleaks-config validation must be taken from the next run set only. Earlier run sets were superseded by subsequent commits.


### 2026-12-30 — latest exact-head verification set

- PR #1164 latest head: `f392accb59a90dbb2402ad540f58da8236478522`. It includes the narrow 33-entry/87-commit Gitleaks allowlist, explicit `--config=/repo/.gitleaks.toml` in the Gitleaks container command, and the privacy-control membership alignment plus missing-organization guidance fix.
- Fresh exact-head runs: CI `52738795675` (migration apply-clean currently applying the full chain), Free Security Certification `52738795936` (all jobs queued), Launch Security `52738795916` (queued), Operationalization `52738795852` (queued), Chain Verification `52738795687` (queued), Schema Drift `52738795928` (queued), and Acquisition Readiness `52738795882` (queued). Earlier exact-head run sets were superseded by the privacy/UI and workflow commits; do not reuse their results for this SHA.
- No new certification or release decision is claimed until these exact-head checks complete.


### 2026-12-30 — pg_net CI warning reconciled against production

- The exact-head migration replay logs continue to emit non-fatal `schema "net" does not exist` warnings from automation triggers in the bare-Postgres CI shim. The shim explicitly skips `pg_net`/`pg_cron` by design; the tests still pass their database assertions.
- Read-only production catalog check confirms `net`, `cron`, and `vault` schemas exist, and `net.http_post(text,jsonb,jsonb,jsonb,integer)` is installed in production project `kgsgqvatyleetyquffya`. This supports classifying the warning as a CI shim limitation, not evidence that production lacks pg_net. It does not certify actual webhook delivery.
- No shim change or production write was made; keep outbound-delivery verification separate from schema/migration tests.


### 2026-12-30 — latest head database replay evidence

- On exact PR #1164 head `f392accb59a90dbb2402ad540f58da8236478522`, CI `52738795675` has completed `Migrations Apply Clean` PASS, Schema Drift `52738795928` migration-test PASS, and Chain Verification `52738795687` fresh database migration chain PASS. The new privacy UI/helper does not alter the database chain.
- Remaining exact-head jobs are still queued/in progress, including unit/type checks, UX, security invariants, operationalization, Gitleaks/MobSF and launch security. No overall certification is claimed.


### 2026-12-30 — latest master integration head rechecked; source security blockers remain explicit

- Latest observed master integration head: `f392accb59a90dbb2402ad540f58da8236478522` (PR #1164 remains draft/open/unmerged). It includes the roster authority migration and test changes previously recorded. Re-read the migration and regression tests at this exact head.
- Exact-head CI run `52738795675`: 14 jobs completed successfully (Session Lifecycle, Lint, Migrations Apply Clean, Type Check, UI/UX Constitution, Edge Functions Type Check, Anti-Slop, Localization, Python Security/Manifest, Design Constitution, Agent Harness, Schema Drift subjob, UI Contract, Unit Tests); UX Gate remains in progress. Do not report the full CI run as complete yet.
- Schema Drift run `52738795928`: all 8 checks passed. Brand Constitution `52738795867`, Capability Foundation `52738795787`, Standalone Feature Completeness `52738795926`, Chain Verification `52738795687`, Operationalization `52738795852`, Launch Performance `52738796015`, Store Readiness `52738795662`, Dependency Review `52738795724`, Cloudflare PR Preview `52738795758`, Agent Harness `52738796116`, and CodeQL `52738795818` passed.
- Acquisition Readiness run `52738795882` is waiting for exact-head CI evidence; gate has not yet executed.
- Security is not green: Launch Security `52738795916` fails on static 20-point audit; ASAL-5 `52738795854` is blocked because Cloudflare Managed Challenge returns HTTP 403 on all three production probe targets; Free Adversarial Security `52738795857` fails because the deterministic audit carries unresolved WARNs; Free Security Certification `52738795936` fails MobSF source scan. These are not waived.
- Static 20-point audit explicitly leaves RLS/effective grants (4), route-by-route server-side authorization (6), object/nested/export/storage tenant scope (7), per-route mass assignment (8), native auth throttling (11), mandatory bot protection (12), and strict server-side input validation (14) at WARN. These require evidence and/or implementation, not a blanket status override. npm production audit reports 0 vulnerabilities.
- MobSF findings include Android manifest minimum SDK and client-side `isAdmin` branches in AdminAnalytics, Announcements, AuditLog, ExpenseClaims, and LeaveManagement. Client UI checks are not accepted as authorization boundaries; underlying RLS/RPC checks need route/data-source-specific verification. Do not suppress the scanner finding without that proof.
- Security correction still present: protected platform roster `platform.riverways_admins` is authoritative, MFA-required entries need JWT AAL2, anonymous/PUBLIC helper execution is revoked, service_role helper access retained, and customer email allowlist entries cannot confer River Ways platform-admin access. CI database fixtures cover active/inactive roster, AAL1/AAL2, legacy customer email and grants.
- The 20-point static audit also reports 0 current-tree secret hits; Gitleaks and TruffleHog completed successfully at this head. Historical secret exposure/rotation evidence remains a separate control and is not inferred from current-tree scan success.
- No production change, real payment, customer-data mutation, DNS update, production deployment or paid Vercel plan action occurred. Production remains NO-GO.


### 2026-12-30 — new operator provisioning now requires MFA

- Added forward-only migration `supabase/migrations/20261230210000_platform_operator_mfa_provisioning.sql` (commit `63d7510bb0875c7d9d0f6d367f775c5e5ec22707`). The service-role-only control-plane bridge now provisions/reactivates new River Ways platform operators with `mfa_required = true`; the authority helper already requires JWT AAL2 for those roster entries.
- The migration deliberately does NOT bulk-change existing platform roster rows: doing so without verifying operator MFA enrollment/recovery could lock out authorized River Ways personnel. Existing rows require a separate controlled enrollment/reconciliation step before tightening.
- Updated `tests/database/18_service_role_rpc_claim_guards.sql` (commit `55904cf522c20f0daf7a7e585fc151e58b99c2dd`) to assert the service-role provisioning bridge sets `active=true` and `mfa_required=true`, then can deactivate the operator. Existing tests also verify AAL1 denial, AAL2 acceptance, inactive denial, customer denial, anon denial, and service_role grants.
- New authoritative integration head: `55904cf522c20f0daf7a7e585fc151e58b99c2dd`. Fresh workflow runs for this exact head have not yet appeared in the GitHub run index; no prior-head pass is inherited.
- Previous head `f392accb59a90dbb2402ad540f58da8236478522`: CI core jobs passed except UX Gate still running at last poll; Schema Drift 8/8 passed. Launch Security static audit, ASAL-5 production probe, MobSF, and Free Adversarial Security remain failed/blocked as detailed above. Acquisition Readiness was still waiting for exact-head CI.
- No production changes or existing-operator bulk MFA changes were made. Production remains NO-GO.


### 2026-12-30 — PR #1206 Control Plane diagnostics improved

- Exact-head Control Plane run `52708933754` on prior head `e2c85ba3a220c68c87437e8627c4fc1d2caf2ce3` completed with verdict FAIL: contract manifest, schema drift, RPC signatures, edge functions, governance schema, dependency audit (0 vulnerabilities), typecheck, lint, unit tests and build passed; security-launch-audit failed; production certification and production E2E remained intentionally BLOCKED.
- The security audit report was truncated by `scripts/avenize_control_plane.py` to its final 3,000 characters, hiding the beginning of the 20-control findings. The visible tail confirms controls 8, 11, 12 and 14 remain WARN; controls 15–20 are PASS. Control 2 (historical secret scan) is the likely remaining hard-fail candidate by elimination, but the precise match is not yet evidenced. Do not waive or whitelist it without exact evidence.
- Implemented diagnostic-only fix on PR #1206 branch: commit `1fa0ef4421cad0b6c69307ee6cf081263444853a` increases captured check output to 12,000 characters; commit `f930010dc487263f38291d27dd2e7206dbd95daf` adds a regression test asserting a 5,000-character diagnostic retains its beginning and end. This does not change any gate outcome.
- PR #1206 remains OPEN/DRAFT/UNMERGED. Latest head `f930010dc487263f38291d27dd2e7206dbd95daf`. No Actions run for this new head was visible at last check; the only commit status observed is Vercel `fabric` failure due to Free-plan build-rate limit. No paid upgrade or production action.
- Next: obtain exact-head Control Plane run and full security audit evidence, then fix the underlying historical secret finding (if confirmed) and continue route/RLS validation. Keep certification/E2E disabled until safe disposable-identity and write approvals are explicitly established.


### 2026-12-30 — MFA provisioning regression and current exact-head status

- Exact-head run `52740625163` on `55904cf522c20f0daf7a7e585fc151e58b99c2dd` confirmed migration replay and the broader schema-drift job passed, but its focused test 18 assertion failed: the service-only control-plane provisioning RPC did not persist `mfa_required = true` for the newly activated disposable operator. The failure is retained; no test was weakened.
- The provisioning RPC migration `20261230210000_platform_operator_mfa_provisioning.sql` was hardened in commit `8f40b79b3359eb76695fe3d211ed17576d818300`: it now reads the signed JWT role directly, rejects null user IDs, upserts the explicit MFA-required value from `EXCLUDED`, checks the persisted value via `RETURNING`, and fails closed if MFA is not persisted. This is a source correction only pending fresh exact-head replay.
- Exact-head CI and security checks for `8f40b79...` have started/queued. Migration replay job `163236212689`, schema drift `163236212670`, chain verification `163236206813`, launch security `163236207377`, and acquisition gate `163236257433` have not yet completed at this update.
- Vercel's GitHub status for `8f40b79...` reports: `Deployment rate limited — retry in 24 hours`. The linked account/project remains on Hobby; no upgrade is authorized. Treat Vercel Preview as temporarily unavailable and do not attempt repeated builds or any paid-plan upgrade. Continue provider-independent CI and source verification; resume Preview only after the rate-limit window.
- On `55904cf...`, Chain Verification, Operationalization, Store Readiness, Launch Performance, Agent Harness, Brand Constitution, Standalone Feature Completeness, Dependency Review and CodeQL passed; Launch Security retained seven WARNs and failed honestly; ASAL-5 failed only because Cloudflare Managed Challenge returned HTTP 403 on production routes; MobSF reported client-side admin UI guard warnings. These findings remain open for evidence-backed remediation.
- No production migration, production deployment, DNS change, customer-data change, live payment, secret disclosure or paid infrastructure upgrade occurred. PR #1164 remains draft/unmerged; production remains NO-GO.

### 2026-12-30 — PR #1206 exact-head Control Plane run in progress

- PR #1206 current head remains `f930010dc487263f38291d27dd2e7206dbd95daf`, OPEN/DRAFT/UNMERGED; base remains `integration/avenize-master-workstream-20261228` at `285baa304874f74de90a18d2432247dea0716846`.
- Exact-head Control Plane run `52740953107`, job `163233753678`, is IN_PROGRESS. Checkout, Node/Python/Deno setup, `npm ci`, Vercel API public-key retrieval and public verification environment hydration have completed successfully. The Control Plane step is still running; no verdict is available yet.
- The Vercel public-key hydration step succeeded without using a service-role key. Production certification and production E2E remain disabled by default; no production writes are authorized or evidenced in this run.
- Workflow logs/artifacts are not yet published while the job is in progress. The diagnostic-output regression test and expanded 12,000-character output capture await exact-head CI execution.
- Do not inherit the previous-head FAIL as the new-head verdict, and do not report a pass until run `52740953107` reaches a terminal conclusion and its report is inspected. Vercel Free/Hobby rate-limit failure remains separate; no upgrade.


### 2026-12-30 — MFA provisioning test diagnostics (PR #1164)

- New integration branch head: `753844e4a81f31b1d365c0760c7405d8f85d80c1`. This is a diagnostic test-only change; it does not claim to fix the provisioning defect.
- The previous exact-head run on `55904cf522c20f0daf7a7e585fc151e58b99c2dd` replayed migrations successfully but failed test 18 at the post-provisioning read-back: no row satisfying `active=true AND mfa_required=true` was observed. The provisioning function itself returned without raising, so the exact persisted row state is not yet explained.
- Added failure diagnostics to `tests/database/18_service_role_rpc_claim_guards.sql` (commit `753844e4a81f31b1d365c0760c7405d8f85d80c1`) to report the actual roster row, signed JWT role, and effective SQL user when the assertion fails. This preserves the assertion and MFA policy.
- PR #1164 remains OPEN/DRAFT/UNMERGED. Fresh Actions evidence for `753844e...` has not yet appeared; do not inherit previous-head results.
- Launch Security still fails on unresolved WARN controls 4, 6, 7, 8, 11, 12 and 14. ASAL-5 production probing is BLOCKED by Cloudflare Managed Challenge (403); MobSF reports minimum Android SDK and client-side admin UI branch findings. None are waived.
- No production changes, production deployment, DNS changes, live payments, customer-data changes, secret disclosure, or paid infrastructure upgrades. Production remains NO-GO.


- Queue update: GitHub has now created exact-head check suites for `753844e4a81f31b1d365c0760c7405d8f85d80c1`: CI run `52742423633`, Schema Drift run `52742423806`, Acquisition Readiness run `52742423668`, security run `52742423667`, and UX/performance run `52742423734`. At the latest poll, the executable jobs were QUEUED (mobile native build jobs cancelled by workflow orchestration; dynamic ZAP/Nuclei jobs skipped by their configured authorization conditions). No new-head pass/fail verdict is yet available.

### 2026-12-30 — historical secret audit false positives isolated and corrected

- Exact-head Control Plane run `52740953107` on `f930010dc487263f38291d27dd2e7206dbd95daf` completed FAIL. The 12,000-character diagnostic capture worked and exposed the precise hard failure: control 2, historical secret scan. Controls 1, 3, 5, 10, 13, 15–20 passed; controls 4, 6–8, 11, 12 and 14 remain WARN. Production certification and production E2E were intentionally BLOCKED, not run.
- The audit output showed no current-tree hits. The historical matches were all in old revisions of the scanner/test fixtures, not evidence of an active credential. Inspected the exact Git blobs for each reported match:
  - scanner-source negative-control representation of a vendored Tesseract WASM token;
  - a source-code comparison checking the synthetic `AKIAIOSFODNN7REALKEY` payload fixture;
  - the explicitly labelled Paystack `sk_live_` negative control in `tests/security/test_historical_secret_scan.py`.
- Narrow path-and-line-content exceptions added to `scripts/security_launch_audit.py` in commits `e9c013c96a6618bf24d28b9011019542e82dcff5`, `e5387873c5a538f372b5d2428524bbeba7b0f06c`, `eae43b9ca2589fd57c625a1178b01ad1755db49c`, and `086d2f82675a75dc53643de07a1241dee463df64`. A regression test was added and corrected in `927b79d80c882feb8d40a44ce043ba697913a595` and `c4fbda51836b2d22153e6a9decf1067a0441edeb`, with final test-string correction `a67b0a358de27953d92a312ce8f88583475a5f65`.
- Exceptions are limited to the exact historical scanner implementation/test fixture paths and known synthetic lines; application-source credentials and the existing same-blob real-secret negative control remain reportable. No secret scanning criteria or gate verdict logic was disabled.
- New exact-head Avenize Control Plane run `52745909042` is QUEUED on `a67b0a358de27953d92a312ce8f88583475a5f65`. This correction is implemented but not yet CI-verified. Do not close control 2 until that run proves the full-history scan passes.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production changes, paid Vercel upgrade, or production opt-ins.


### 2026-12-30 — Latest exact-head CI orchestration and ASAL-5 result

- Re-polled commit `753844e4a81f31b1d365c0760c7405d8f85d80c1` using the commit's pull-request workflow runs. CI run `52742423633` and Schema Drift run `52742423806` reached terminal `cancelled` state; their substantive jobs were cancelled by workflow orchestration. Do not treat these as passes or failures of the code under test.
- Schema Drift's independent `shadowed-columns` job `163238724788` completed SUCCESS. The remaining schema-drift jobs were cancelled, so this is a partial result only.
- ASAL-5 run `52742423691`, job `163238717414`, completed FAILURE. Its local contract unit tests passed 7/7 and `npm audit --omit=dev --audit-level=high` reported 0 vulnerabilities. The production probe was BLOCKED at `https://avenize.com/`, `https://avenize.com/security`, and `https://app.avenize.com/app`: Cloudflare Managed Challenge returned HTTP 403 on all three, so origin security headers could not be inspected. Gate correctly exited 2; blocked is not pass.
- This ASAL-5 failure is a production-probe reachability limitation, not evidence that the MFA provisioning regression is fixed. The diagnostic CI attempt was cancelled before its diagnostic assertion could be relied upon; no row/JWT/current_user output was recovered.
- Current MFA provisioning migration and test were inspected. The migration uses `auth.jwt()->>'role'`, an MFA-required upsert, a `RETURNING mfa_required` assertion, and service_role-only EXECUTE. The focused test reads back the row and reports JSON/JWT role/current_user on failure. Root cause remains unproven; do not make a speculative migration change or weaken the test.
- Next actions remain: obtain an uninterrupted exact-head run for the diagnostic assertion; establish the precise reason for the missing/incorrect roster row; then correct and re-run fresh replay plus test 18. Separately arrange a safe, authorized ASAL-5 probe path that can inspect the origin without disabling production bot protection. No production security controls were changed.
- PR #1164 remains OPEN/DRAFT/UNMERGED. No production migration, permissions, data, payment, DNS, deployment, or paid-plan changes were made. Production remains NO-GO.

### 2026-12-30 — PR #1206 scanner remediation consolidated; duplicate ACL migration removed

- Further inspection of the PR diff found two newly added migrations with the same anonymous-core-table ACL closure. The preliminary shorter-z migration duplicated the later final-order ACL closure and was removed from the unmerged PR branch in commit `7e7fee9b30032c433a980b66d34a5467c1a42bd9`. The later final-order migration remains; the branch now contains one ACL closure migration.
- Historical scanner remediation was narrowed to exact known fixture lines, with regression cases for the escaped Tesseract token representation, synthetic scanner payload comparison, and labelled negative-control Paystack key. Latest commits: `086d2f8`, `c4fbda5`, `a67b0a3`.
- New exact-head Control Plane run `52746305815` is QUEUED on `7e7fee9b30032c433a980b66d34a5467c1a42bd9`. Earlier run `52745909042` is tied to an older head and cannot certify this revision. Await the new run's test and full-history scan results.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production migration or deployment.


### 2026-12-30 — Targeted exact-head migration replay retry

- The initial exact-head CI run `52742423633` was cancelled before the migration replay job could provide a meaningful result. Retried only the `Migrations Apply Clean` job using GitHub's job rerun action; new job ID `163252596915` is queued under run `52742423633`.
- The retry is intended to execute the full migration replay and test 18 on the unchanged exact head `753844e4a81f31b1d365c0760c7405d8f85d80c1`. It has not started and therefore provides no pass/fail evidence yet.
- Reviewed the current MFA provisioning migration and its regression test. The migration explicitly checks the signed JWT role, performs an MFA-required upsert, verifies `RETURNING mfa_required`, and grants EXECUTE only to service_role. The test captures the persisted row plus JWT role/current_user if the assertion fails. The failure's cause remains undiagnosed until a non-cancelled run emits the diagnostic.
- Reviewed the historical role-immutability migration. It only guarded `role` and `member_kind`, did not protect `business_id`, and is absent from the production migration ledger. A new production closure must cover both privilege escalation and tenant reassignment, while preserving legitimate controlled staff lifecycle operations. Do not replay the old migration wholesale or assume it solves the live gap.
- No code change made on this evidence alone: the current critical staff policy/trigger and supported transfer workflows must be traced before designing a safe forward-only guard. Do not block legitimate lifecycle RPCs or create a speculative bypass.
- PR #1164 remains OPEN/DRAFT/UNMERGED; production remains NO-GO. No production mutation, migration, permission, customer-data, payment, DNS, deployment, or paid-plan change.

### 2026-12-30 — first-pass Edge Function input-boundary inventory

- Reviewed all 36 Edge Function entrypoint files on the PR branch. Most browser/user-facing JSON handlers already call the shared `parseStrictJsonObject` and `rejectUnknownFields`; the custom WebAuthn endpoint uses `parseWebAuthnRequest` and enforces a 64 KiB body cap.
- The remaining no-shared-parser cases are not all equivalent: several are bodyless internal/cron endpoints or retired 410 shims; discovery ingestion and plan-catalog sync derive their work from authenticated membership/platform-admin context rather than client-supplied mutation payloads. Do not mechanically force a JSON schema onto bodyless machine endpoints.
- Three provider webhook handlers (`paddle-webhook`, `paystack-webhook`, `resend-webhook`) correctly authenticate the raw body with provider signatures before privileged mutations, but currently use unbounded `req.text()` and direct `JSON.parse` without a common bounded JSON-object envelope parser. This is a concrete input-boundary hardening target; preserve raw bytes for signature verification and provider forward compatibility, and validate only the fields the handlers actually consume.
- `dispatch-webhooks` already uses strict JSON parsing, rejects unknown request fields, and bounds the request body. `dispatch-webhook-deliveries` is authenticated by the server-side internal-secret RPC and does not consume a request body.
- No webhook changes have been made yet; this is a source inventory, not a completed remediation. Next after scanner exact-head validation: introduce a bounded raw-body reader/object parser, test size/invalid/non-object cases, and apply it to the three signed webhook handlers without changing signature semantics or payment settlement logic.


### 2026-12-30 — exact-head migration replay exposes persisted MFA=false

- Targeted rerun job `163252596915` under CI run `52742423633` completed FAILURE on integration head `753844e4a81f31b1d365c0760c7405d8f85d80c1`. Migration application, schema queryability, RLS attack suite, cross-module/relationship authorization journeys, money-table write lockdown, and earlier service-role checks all passed. Test 18 then failed at the operator provisioning read-back.
- Diagnostic row was `{"active":true,"user_id":"00000000-0000-0000-0000-000000000099","updated_at":"2026-12-30T12:11:23.672208+00:00","mfa_required":false}`; JWT role was `service_role`, effective SQL user `postgres`. The service-role bridge returned without error but did not leave MFA required.
- Source migration `20261230210000_platform_operator_mfa_provisioning.sql` explicitly inserts/upserts `mfa_required=true`, returns and checks the value, and restricts EXECUTE to service_role. The observed persisted false is therefore an unresolved migration-order/application/trigger/runtime discrepancy. Do not assume the migration source is the definition that executed; inspect the effective function definition and table triggers in the clean replay before patching.
- No MFA assertion was weakened, no existing operator roster row was bulk changed, and no production change occurred. Production remains NO-GO.
- Confirmed the live policy definition in `20260912223927_security_launch_hardening_v3.sql`: `staff_self_update` allows a member to update their own staff row, with only `user_id=auth.uid()` in USING/WITH CHECK. The historical role/member_kind trigger does not protect `business_id` and is absent from the production migration ledger. Staff directory workflows include invite, functional-role assignment, offboarding and reactivation; no verified supported business-transfer RPC has yet been identified. Do not add a blanket trigger until the full lifecycle path is traced.
- Exact-head CI partial outcomes: Schema Drift job `163252598946` SUCCESS; Design Constitution job `163252678912` SUCCESS; Migrations Apply Clean job `163252596915` FAILURE at test 18. ASAL-5 remains blocked by Cloudflare Managed Challenge 403 as recorded above. PR #1164 remains OPEN/DRAFT/UNMERGED; no deployment or paid-plan change.

### 2026-12-30 — bounded raw-body validation added to signed provider webhooks

- Added shared `readBoundedRawBody` and `parseStrictJsonObjectText` helpers in `supabase/functions/_shared/strictJsonObject.ts`. The reader enforces a streaming 1 MiB ceiling (including when Content-Length is absent), rejects invalid UTF-8, and preserves a UTF-8 BOM so the HMAC input remains byte-for-byte equivalent for valid UTF-8. Parsing occurs only after signature verification and requires a top-level JSON object.
- Applied the helper to `paddle-webhook`, `paystack-webhook`, and `resend-webhook`. Provider signature algorithms, raw-body signing inputs, payment ledger settlement, idempotency, and forward-compatible unknown provider fields remain unchanged. Added type/length checks for event identity and required payload object/reference/message identifiers before privileged database operations.
- Added shared tests for valid raw-body preservation, bounded streaming rejection, malformed JSON, non-object JSON, and BOM preservation. Relevant commits: `bbc5d8d`, `212792f`, `1e17fbf`, `1f35d73`, `b25cf03`, `1a5af8d`, `b295905`, `c538af0`.
- Exact-head Control Plane run `52747667523` is QUEUED on `c538af0371e2f2f84480ffde002c8df35c1b3ae4`. Earlier runs `52746305815` and `52747499711` were cancelled when newer commits superseded their heads; neither certifies the scanner or webhook changes. Await this latest run's Deno type checks, shared tests, full-history scanner, and Control Plane verdict.
- No production webhook configuration, provider secret, payment data, or production database was changed. PR #1206 remains draft/unmerged.


### 2026-12-30 — multi-business campaign tenant resolution

- Source review found `campaign-send` selected the caller's first staff membership with `limit(1)`. For users who belong to multiple businesses, this could bind the send request to an arbitrary tenant and reject a legitimate campaign in another active business.
- Corrected the flow to parse the campaign identifier, collect the caller's active memberships, load the campaign only when its business is in that membership set, and then authorize the owner/admin/manager role on the exact matching business before reading recipients or changing campaign state.
- Preserved the subsequent campaign claim, recipient filtering, per-event queue processing, and reconciliation scope. Added a regression assertion for multi-tenant resolution in `tests/security/edge-request-validation.test.ts`.
- Commit: `40605651dfff5b9455144f01c7c1988bcc9ab074`. Branch ref update succeeded using expected-head compare-and-swap from `c538af0371e2f2f84480ffde002c8df35c1b3ae4`.
- New exact-head Control Plane run `52748755174` is PENDING for the new commit. Earlier run `52747667523` remains IN_PROGRESS but is on the superseded `c538af0` head and cannot certify this change. No CI pass is claimed.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production database, customer data, payment, webhook configuration, deployment, DNS, or paid-plan change.
### 2026-12-30 — MFA provisioning regression isolated to effective database behavior (diagnostic follow-up)

- Targeted rerun `163252596915` on integration head `753844e4a81f31b1d365c0760c7405d8f85d80c1` applied all 490 repository migrations cleanly (`PASS: every migration applies cleanly`). The RLS attack suite, cross-module journey suite, and money-table write-lockdown suite also passed before test 18.
- Test 18 reproduced the platform-operator MFA failure: the bridge call returned successfully under JWT role `service_role`, but the row read back as `active=true, mfa_required=false`. The current migration source explicitly writes `true`; therefore the effective function definition and any non-internal triggers on `platform.riverways_admins` must be inspected before any corrective migration is authored.
- Added failure-only diagnostics to `tests/database/18_service_role_rpc_claim_guards.sql` to emit `pg_get_functiondef(...)` and all non-internal triggers on the roster table. Commit: `96caa86107a8334d1c7bc38b007a4fd67b68c63d`. This is instrumentation only, not a fix. No exact-head workflow run was returned yet for this commit; no validation is claimed.
- Keep the MFA assertion strict. Do not bulk-modify existing operators or weaken the role/MFA boundary. Next action: obtain exact-head test output including effective function and trigger definitions, then fix the actual source of the persisted false value and rerun the full database suite.
- No production changes. PR #1164 remains draft/unmerged; production remains NO-GO.
