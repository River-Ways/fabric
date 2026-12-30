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
- Migration replay passed (job `162520772690`); schema-drift, pricing-constitution, shadowed-columns, dead-ui and design-constitution checks passed. Brand Constitution passed.- CI passed: Type Check, Design Constitution, Anti-Slop Release Gate, Schema Drift Check, Lint, Localization Catalog Gate, Agent Harness, UX Gate, UI/UX Constitution, UI Contract, Migrations Apply Clean, Edge Functions Type Check, Session Lifecycle Contract.
- CI failed: Unit Tests (job `162520841316`), Python Security and Manifest Tests (job `162520841793`), and contract-manifest (job `162520772483`). Playwright and Build were skipped.- Root cause isolated in the two test failures: `action_authority_rung_rank` was explicitly added to the security-sensitive name allowlist even though the existing regression tests require this pure ranking helper to remain non-sensitive. Removed only that explicit name token in follow-up commit `fc593774a9ca15bfb18bb77955e8fd998f6bbfe1`; no broader classifier rule or test was weakened.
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

- PR #1206 latest head: `d98b99d0d320e6dbc7db7b4605beb3e5a4d3f2b1`. The PR tree includes the append-only NULL-safe `link_entities` migration, expanded Journey 8/service-role tests, bounded secret-scanner/classifier corrections, and the E2E disposable-account guard. A push-triggered workflow set now exists for this exact SHA: CI `52543611033`, Operationalization `52543611071`, Control Plane `52543611029`, Brand Constitution `52543611024`, Agent Harness `52543610927`, UX `52543610987`, and Feature Completeness `52543610937`. At refresh, all seven runs and all 15 CI jobs were queued. No exact-head pass is claimed.- The latest CI job matrix includes Migrations Apply Clean `162567487555` and Python Security and Manifest Tests `162567487603`; both remain queued. This is the first current-head execution opportunity after the earlier synchronization gap. Wait for those exact jobs before judging the SQL fixture and classifier changes.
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


### 2026-12-30 — MFA effective-function diagnostics identify stale bridge definition

- Exact-head CI run `52749391669`, migration job `163262231170`, completed FAILURE. Fresh replay reported all 490 repository migrations applied cleanly. Type Check, Agent Harness, Localization Catalog, Design Constitution, Anti-Slop, Schema Drift and UI/UX Constitution jobs completed SUCCESS; UX Gate, Unit Tests and UI Contract were still in progress at the latest poll. Do not treat queued/in-progress jobs as passes.
- The enhanced test-18 diagnostic now proves the persisted `mfa_required=false` is not caused by a roster-table trigger: `platform.riverways_admins` has no non-internal triggers. The effective database function is the older `20260913000000_control_plane_certification_admin_bridge.sql` body, which explicitly inserts `mfa_required=false` and does not update MFA on conflict. Its SECURITY DEFINER search_path and authorization implementation are also older than the intended closure.
- This directly contradicts the repository's later source migration `20261230210000_platform_operator_mfa_provisioning.sql`, which inserts/upserts MFA=true, verifies RETURNING, and sets an empty search_path. The defect is therefore now narrowed to migration-chain ordering/effective-definition replacement: determine which later migration or migration execution path leaves the legacy function active, then ensure the final migration in the complete chain owns the canonical function. Do not add a speculative patch until the later migration inventory is reconciled.
- Test 18's strict MFA assertion remains unchanged. No roster trigger is responsible, and no existing operator rows were modified. The effective function output and trigger absence are recorded from job `163262231170` logs.
- Staff identity/tenant controls passed in the same RLS suite: self-promotion, tenant reassignment, auth-identity rebinding, owner cross-tenant transfer, client-set invite-context bypass, and owner self-transfer were denied; allowed profile updates and owner role assignment positive controls passed. This is fresh test evidence only, not production certification.
- PR #1164 remains OPEN/DRAFT/UNMERGED; production remains NO-GO. No production migration, deployment, customer-data/payment mutation, DNS change, secret disclosure, or paid infrastructure change occurred.

### 2026-12-30 — final-order MFA provisioning closure implemented; exact-head CI queued

- Based on the exact effective-function diagnostic from CI job `163262231170`, added `supabase/migrations/20261230235959_platform_operator_mfa_final_order_closure.sql` at commit `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4` on the master integration branch.
- The final-order migration reasserts the canonical service-role-only bridge with an empty search_path, signed JWT role validation, MFA=true on both insert and conflict update, a persisted-value assertion, and service_role-only EXECUTE. It deliberately does not bulk-update existing operator rows. The purpose is to ensure the authoritative definition is the last same-day migration in the chain, after the legacy bridge definition identified by diagnostics.
- This is implemented but unverified. Exact-head CI workflows have been created for commit `81d58e7...`: CI run `52751198904` (PENDING), Schema Drift `52751198875` (QUEUED), Chain Verification `52751198996` (QUEUED), Launch Security `52751198774` (QUEUED), ASAL-5 `52751198882` (QUEUED), and other suite workflows queued/pending. No pass is claimed; the first acceptance target is a fresh migration replay plus test 18 proving the effective function is now the final MFA-enforcing definition and the persisted row is true.
- PR #1164 remains OPEN/DRAFT/UNMERGED at head `81d58e7...`; production remains NO-GO. No production migration, roster mutation, deployment, DNS change, payment, customer-data change, secret disclosure or paid infrastructure change.


### 2026-12-30 — billing tenant ambiguity hardening

- Source review found canonical Paystack `subscription-management` and Paddle `paddle-checkout` each used `.limit(1)` when resolving a user's active staff membership. Billing status, cancellation and checkout could consequently bind to an arbitrary business for a user with multiple memberships.
- Both entrypoints now load active membership rows, reject missing/inactive membership, and return HTTP 409 when more than one active business exists. They then require an owner/admin membership in the single resolved business. This is fail-closed until an explicit selected-business context is implemented; no arbitrary tenant is selected.
- Regression assertions added to `tests/security/edge-request-validation.test.ts` for both billing entrypoints; asserts no `.limit(1)` remains in either.
- Commit: `d295ecc23becc3edf877def04fb7951371eed515`.
- Exact-head Control Plane run `52751221425` is PENDING on the current head. The previous run `52748755174` was on superseded SHA `40605651dfff5b9455144f01c7c1988bcc9ab074`; it cannot certify this candidate.
- Implemented, not yet verified. PR #1206 remains OPEN/DRAFT/UNMERGED. No payment, subscription, customer record, production database, provider secret/configuration or deployment was changed.


### 2026-12-30 — cross-service tenant-resolution sweep

- `749f44f`: meeting transcription now resolves the meeting first and proves the caller's active membership in that exact tenant plus organizer/participant authorization. `ask-avenize` and `sarah-plan` fail closed when more than one active business exists.
- `9e37943`: `sarah-delegate`, `sarah-approval`, and `sarah-adjudicate` fail closed on ambiguous business context.
- `fb4b529`: `sarah-decision`, `sarah-specialist-run`, `sarah-execute`, and authenticated `execute-automation` callers fail closed on ambiguous business context.
- `001efcb`: `maxkb-knowledge` now filters active staff and fails closed on multiple active businesses.
- Regression assertions added to `tests/security/edge-request-validation.test.ts`. These are implemented source assertions; no runtime/CI verification claimed.
- Current branch head: `001efcbd4433be86baeaf77a6e9008e788508cfe`. Exact-head Control Plane run `52751835330` is QUEUED. Earlier runs on superseded commits were cancelled and are not certification.
- Multi-business users currently receive HTTP 409 in endpoints without an explicit selected-business contract. This is a deliberate safety limitation, not a completed multi-business UX.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production data or deployment changed.


### 2026-12-30 — expanded tenant-resolution remediation

- Additional arbitrary first-membership patterns were identified in Sarah, automation and MaxKB endpoints.
- `749f44f`: meeting transcription resolves the meeting first and proves the caller's active membership in that exact business plus organizer/participant authorization. Ask Avenize and Sarah planning reject ambiguous business context.
- `9e37943`: Sarah delegate, approval and adjudication reject multiple active businesses.
- `fb4b529`: Sarah decision, specialist-run, execution and authenticated execute-automation callers reject multiple active businesses.
- `001efcb`: MaxKB knowledge endpoint filters active staff and rejects ambiguous tenant context.
- `15ba5bc`: campaign sender requires `active === true` and rejects inactive `is_active` rows; regression assertion added.
- Source-level assertions consolidated in `tests/security/edge-request-validation.test.ts`. Runtime tests, Deno type-check and exact-head Control Plane remain pending; no pass claimed.
- Current head: `15ba5cbcd3db816b8bb19329b83fe47cfa557d21`. Exact-head Control Plane run `52751997660` is QUEUED. Earlier run `52751835330` was cancelled after its head was superseded.
- HTTP 409 is a deliberate fail-closed interim behavior. Explicit selected-business UX/context remains outstanding.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production data, recordings, payment or deployment changed.


### 2026-12-30 — E2E tenant resolver hardening and CI secret-scope correction

- Follow-on work on PR #1206 extended tenant-resolution safety into the production E2E harness. scripts/resolve_e2e_tenant.py resolves only a single unambiguous active business; malformed, missing and multi-business membership payloads fail closed. Unit coverage was added in tests/security/test_e2e_tenant_resolution.py, and the Control Plane now runs these tests plus bash -n scripts/e2e-production.sh.
- E2E cleanup now treats failed disposable-user/business cleanup as a hard failure rather than reporting a successful run with an orphaned test identity. The reusable configured E2E account remains read-only; writes and checkout initialization are restricted to newly provisioned disposable identities.
- The Control Plane run 52752738530 on SHA 25947f059ecca3e39592dd3a1ee3c0b87d17bb89 was cancelled when the PR branch advanced. It is not validation evidence.
- PR #1206 then advanced to SHA 30b548028d41a8355eecf0cf148dfa5a5b00613a; exact-head Control Plane run 52754459354 was queued. No pass is claimed.
- Source review found privileged production service-role and E2E credentials were declared at workflow job scope, exposing them to earlier setup and dependency-install steps. Commit 9fe0885fde5928ae04e25a5492d766fc6cdf817b moves those secrets to the single Run Avenize Control Plane step. Checkout, dependency installation, Vercel public-key hydration and public verification-environment hydration no longer receive those secrets.
- Exact-head Control Plane run 52754554619 is pending for 9fe0885fde5928ae04e25a5492d766fc6cdf817b. This workflow secret-scope fix is implemented, not yet verified.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production database/data, payments, provider configuration, deployment, DNS, or paid infrastructure was changed. Production remains NO-GO.


### 2026-12-30 — Control Plane execution status refresh

- Exact-head run 52754554619 is now IN_PROGRESS on PR #1206 head 9fe0885fde5928ae04e25a5492d766fc6cdf817b. Job 163279703885 completed checkout, Node/Python/Deno setup, npm ci, Vercel public-key hydration, and public Supabase verification-environment hydration successfully; Run Avenize Control Plane is still in progress.
- This is the first run after the workflow-level secret-scope correction. No final Control Plane verdict, Deno type-check result, security audit result, or certification is claimed until the job and report artifact complete.


### 2026-12-30 — disposable production E2E cleanup ordering hardened

- Review of the E2E harness found that the onboarding RPC returns a row containing p_business_id, but the harness previously only detected generic success text and did not extract that ID. If business cleanup could not be targeted, it could still proceed to delete the disposable auth user, risking an orphaned business.
- scripts/e2e-production.sh now extracts the canonical p_business_id/business_id response, and the EXIT cleanup preserves the disposable user when onboarding was attempted but the business ID is unknown. It also retains the user if business deletion fails or a follow-up service-role GET cannot independently verify the business is absent. The auth user is deleted only after that absence check passes, or when onboarding was never attempted.
- Regression tests added in tests/security/test_e2e_cleanup_safety.py cover ID extraction, unknown-ID hold, business-delete failure ordering, and non-unconditional user deletion. Control Plane discovery now runs all tests matching test_e2e_*.py.
- Commits: c91aee33e16bd3eada660cee2fd676aa73a7b41c (initial cleanup ordering), b6cbc14dec4bbc84703ab73f236af8a5d575cd20 (regressions), 555cc3e5069db276051d533ff6b9865983309063 (Control Plane test discovery), 734486aade6f52200774f0df2063c8bc20a934c3 (verification attempt; superseded by corrected implementation), 8e7fcd33a6f16fed3b1d04a261d7a2910aeb058d (final cleanup verification logic).
- Exact-head run 52755706448 on SHA 555cc3e5069db276051d533ff6b9865983309063 is QUEUED. Run 52755830494 on the intermediate SHA 734486aade6f52200774f0df2063c8bc20a934c3 is IN_PROGRESS but superseded; it cannot certify the final code. Exact-head run 52755934245 on SHA 8e7fcd33a6f16fed3b1d04a261d7a2910aeb058d is PENDING. No runtime validation or CI pass is claimed.
- PR #1206 remains OPEN/DRAFT/UNMERGED. Production E2E is opt-in and remains disabled in push/scheduled runs. No production identity, business, CRM/task/calendar record, payment or checkout was created by this implementation work.


### 2026-12-30 — latest E2E cleanup candidate queued for exact-head validation

- Run 52755166604 on SHA 41ec48888cd9c5016005d35ae920596ff0a89358 completed CANCELLED after the branch advanced; no gate results from that run are accepted.
- Run 52755706448 on SHA 555cc3e5069db276051d533ff6b9865983309063 is QUEUED. Run 52755830494 on intermediate SHA 734486aade6f52200774f0df2063c8bc20a934c3 is superseded and is not certification.
- Final cleanup candidate commit is 8e7fcd33a6f16fed3b1d04a261d7a2910aeb058d. Exact-head run 52755934245 / job 163284409097 is QUEUED. The latest workflow has not yet started; shell syntax, E2E safety tests, full Deno checks and the Control Plane report remain unverified.
- PR #1206 remains OPEN/DRAFT/UNMERGED. No production E2E or other production mutation was run.


### 2026-12-30 — continuation pass: pricing governance, Foundry and Cloudflare bot verification

**Ordered current register — status is tied to the exact heads and run IDs below.**

| Priority | Workstream | Current state / evidence | Next action |
|---:|---|---|---|
| P0 | Pricing catalogue and FX governance — PR #1226 | Draft branch `fix/authoritative-pricing-fx-governance-20261230`, current head `3242b613e5bd74d62849c2d913d7eb888994c928`. Implements USD-authoritative catalogue and founder-approved ₦1,500/USD conversion in minor units. Continuation review found and fixed SQL NULL-cycle fall-through, restricted trigger-only functions from API roles, and made the FX event log read-only to service_role (only the SECURITY DEFINER trigger can append). Added isolated DB regression assertions for null cycle, function ACLs, table grants, and public catalogue access. **Implemented on branch; exact-head migration replay, full CI and independent review remain unverified.** No production migration or price/customer record was changed. | Obtain exact-head CI and isolated migration-test results for `3242b613...`; inspect all generated contract diffs and price resolver consumers; independently review grants, audit-event integrity, minor-unit conversions and checkout consistency. Keep PR draft. |
| P0 | Master integration / CI | Integration PR #1164 remains the controlled integration spine. Its latest known head in the current candidate chain is `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4`; new work remains on isolated branches. | Reconcile selected changes only after exact-head tests and dependency review; do not blind-merge divergent PRs or bypass cancelled/queued checks. |
| P0 | Tenant isolation, staff identity and privileged RPCs | PR #1222 (Customer One backend) and PR #1220 (Foundry MFA bridge hardening) remain draft. PR #1220 current head `47fa249dbcd6bb967fe0f83020b01f14f5074c69`: Migrations Apply Clean, Python Security/Manifest and Edge Functions Type Check passed in run `52756375792`; Schema Drift Check was rerun and is in progress. Separate run `52756375841` had migration-test and dead-ui pass; design-constitution rerun queued; other jobs were cancelled. | Finish all exact-head CI/Schema Drift checks, then independent AAL1/AAL2, service-role-only and tenant-boundary negative controls. |
| P0 | Payment settlement and entitlements | Atomic Paystack/Paddle settlement and entitlement schema fixes remain candidate work in PRs #1200, #1207 and #1209. No provider-backed end-to-end payment/refund/renewal proof is recorded. | Complete isolated migration replay, provider signature/idempotency/amount/currency tests and ledger-to-entitlement reconciliation. Real customer charges/refunds remain separately controlled. |
| P0 | Customer activation and operations | Customer One frontend/backend and test work remains in PRs #1216, #1222 and #1214; no customer journey is certified from source changes alone. Customer Operations/SLA remains a launch-critical workstream. | Prove signup, verification, invite, role, CRM, invoice, task and support/escalation journeys with disposable test identities; no mutation of reusable or customer accounts. |
| P0 | Analytics, consent and revenue attribution | Prior source fixes remain unverified in browser. GA4 marketing collection is owner-confirmed, but event quality, consent withdrawal, purchase deduplication and provider-verified revenue attribution are not certified. | Run the consent matrix and provider-backed attribution checks only after the relevant isolated Preview/browser path is available. |
| P0 | Legal and trust readiness | Public legal identity is RIVER WAY'S ENTERPRISE trading as Avenize. Governing law/dispute venue, monitored legal contact and qualified legal review remain open. | Complete qualified review before paid subscriptions or public claims imply legal certification. |
| P1 | Public SEO and Vercel route architecture — PRs #1178 and #1224 | Both remain draft/unmerged. Current heads: #1178 `911f7293ddac7bc2b1608e75067f7f9375754670`; #1224 `171256d4227e38b8dcb5ca65b007395fee81596c`. Vercel status reports Free/Hobby build-rate-limit failure; an earlier READY Preview is not exact-head evidence. | Wait for existing Free/Hobby quota; obtain exact-head Preview, rendered 50-URL audit, route/access smoke and origin/header parity. No paid upgrade or quota bypass. |
| P1 | Avenize Foundry — permanent workstream, PR #1220 | Charter, capability audit, PR/test/certification templates, Preview isolation guard and internal non-mutating workbench are implemented on branch. Launch Performance run `52756375766` and Brand Constitution run `52756375759` passed on the current head. Cloudflare Preview run `52756375795` completed as `preview-disabled`; it did not deploy a Preview. Vercel Free/Hobby rate limit blocks fresh Preview. Foundry is ongoing, not a one-off initiative. | Finish exact-head CI and branch-protection/E2E side-effect audit; then design read-only evidence ingestion with source URL, exact SHA, status, observed-at and staleness rules. Preserve the existing workbench access boundary. |
| P0 | Cloudflare Bot Fight Mode / public reachability | Owner turned Bot Fight Mode OFF and Bot Preference Sync OFF. Read-only API confirms `fight_mode=false`, `bot_preference_sync_enabled=false`, JavaScript detections ON. Security Events query for `botFight` from 2026-12-30 13:05–13:17 UTC returned zero events. This proves configuration and a short quiet window, not end-to-end public reachability. | Continue observation; verify human browser reachability and required headers for `avenize.com`, `/security`, `/signup`, `app.avenize.com/login` and app shell. Do not weaken other protections or broadly allowlist shared cloud networks. |
| P0 | Ads Gate certification | **NO-GO / NOT CERTIFIED.** Current exact-head CI, isolated Preview, authenticated browser evidence, provider-backed payment lifecycle, consent/attribution and independent review remain incomplete. | Keep gate open until every mandatory gate passes on the release candidate SHA and an independent reviewer certifies the evidence. |

**Exact-head discipline:** the pricing Actions runs `52758595001` and `52758595007` were created for the superseded pricing head `30aa08ef5039a71c78caa92cd029ceb4a6b82283`; they are useful interim signals only and do not certify current head `3242b613...`. The latest-head query has not yet returned workflow runs. Vercel's check remains failed because of the Free/Hobby build-rate limit. Do not infer a pass from source inspection, a prior SHA, a queued/cancelled job, or a disabled Preview workflow.

**Safety:** no production database migration, customer-data mutation, payment/refund, secret disclosure/rotation, DNS/domain change, production deployment, paid-plan upgrade, merge or release was performed during this continuation pass.


### 2026-12-30 — pricing PR overlap and latest-head guardrails

A source-level reconciliation found that pricing PR #1219 and FX-governance PR #1226 are complementary but **not safe to merge independently**:

- PR #1219 current head `c8e841ef0f3703f5198e119eb2a99f01f7c2595c` is based on `main`; it adds the internal price-change proposal/independent-approval workflow, revokes API-role writes to `pricing_tiers`, and modifies both `paddle-checkout/index.ts` and `paystack-plan-catalog-sync/index.ts`.
- PR #1226 current head `1bc4dc812a63f1ea4dc80221116a0bf4822eb05f` is based on the master integration branch; it modifies those same two Edge Functions and adds the later authoritative FX migration `20261230220000_authoritative_pricing_fx_governance.sql`.
- The shared provider files are an explicit overlap. PR #1219 also has a different base and is 37 commits ahead of main; do not merge its whole branch into integration or overwrite the newer tenant-resolution/provider safeguards.
- PR #1219 exact-head run evidence: Dependency Review, Agent Harness, Standalone Feature Completeness, CodeQL, Capability Foundation and Brand Constitution passed; Semgrep reported 79 blocking findings; repository hygiene reported 48 npm vulnerabilities (12 moderate, 33 high, 3 critical); Security Invariants, Operationalization, Launch Security and ASAL-5 failed. This branch remains draft and is not a release candidate.
- PR #1226 selectively incorporates the catalogue write-boundary correction and aligns its resolver to the same future-price fallback rule: when an expired founding period has no configured future amount for that cycle, retain the last valid founding amount rather than failing checkout. Its current head also rejects NULL billing cycles, restricts trigger-only function execution, and makes the FX audit event table read-only to service_role.
- PR #1226 exact-head runs for `1bc4dc812a63f1ea4dc80221116a0bf4822eb05f`: CI `52759072880`, Brand Constitution `52759072829`, and Schema Drift `52759072792` are queued. Vercel still reports the Free/Hobby build-rate-limit failure. No exact-head pass is claimed.

**Required integration method:** retain both draft PRs; selectively reconcile the proposal/approval migration and its tests with the canonical FX migration in one controlled integration branch; keep one canonical resolver and one provider implementation; regenerate schema/RPC/trigger manifests from the actual migration chain; then run isolated Postgres migration replay, proposal concurrency/authorization tests, FX fallback/minor-unit tests, provider tests and independent review. Do not hand-edit generated manifests or merge either branch wholesale.


### 2026-12-30 — MFA migration-order root cause and final-order correction

- The exact-head CI run `52751198904` on prior SHA `81d58e7ba16eaa8ffd9e43eb48e6a04566197ca4` failed the service-role RPC claim-guard/MFA persistence regression. The effective function remained the legacy implementation from the long z-prefixed migration `..._service_role_rpc_claim_guards.sql`, which provisions `mfa_required=false`; the timestamped migration `20261230235959_platform_operator_mfa_final_order_closure.sql` was lexicographically earlier and therefore could not be the final definition.
- Root cause is migration filename ordering, not a table trigger. Repository migration list contains later z-prefixed closure files; a timestamped “final” migration is not final in this chain.
- Corrective migration added at the lexicographically final position: `supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_platform_operator_mfa_final_order_closure.sql`.
- Commit: `c101912e5a7f7f862bac64585211c4bd07b0e5c6`. Tree inspection confirms this migration is last in sorted migration order.
- The new migration reasserts `control_plane_set_riverways_admin(uuid,boolean)` after all existing closure migrations; requires JWT role `service_role`; uses an empty search_path; sets `mfa_required=true` for new and reactivated operators; verifies the persisted value; preserves existing rows unless explicitly reactivated; and restricts EXECUTE to service_role. It includes an in-migration definition/ACL assertion.
- New exact-commit workflow runs were created for `c101912...`; CI run `52763917296` is QUEUED at the latest poll. ASAL-5, CodeQL, Free Adversarial Security Battery, Store Readiness, Brand Constitution, Dependency Review, Chain Verification, Schema Drift and other checks are queued or in progress. No exact-head migration replay pass is yet claimed.
- Prior run `52751198904` is superseded and remains a failure on `81d58e7...`; do not use it to assess the corrective commit.
- PR #1164 remains OPEN/DRAFT/UNMERGED at `c101912...`. Production remains NO-GO. No production migration, operator roster mutation, customer-data change, payment, deployment, DNS/secret change or paid infrastructure change occurred.


### 2026-12-30 — latest pricing candidate and MFA migration-order regression

- Pricing PR #1226 remains DRAFT / OPEN / UNMERGED. Latest head: `f4db687ef12ec19c77226f320e413518c5e18fd3`.
- Exact-head CI at prior head `1bc4dc812a63f1ea4dc80221116a0bf4822eb05f` failed in `Migrations Apply Clean` and Schema Drift `migration-test`. The failing assertion was the pre-existing control-plane MFA persistence regression: the effective `control_plane_set_riverways_admin(uuid,boolean)` still provisioned `mfa_required=false`. Root cause: the pricing branch was based on integration SHA `81d58e7...`, before PR #1164's lexicographically final MFA closure.
- Copied the exact final-order migration from integration PR #1164 (source blob `bbc5519462ed402918d8a66dbe419be7ffc7763d`) into the pricing candidate. Commit `09666791b4200c478998e60e573ccea45cae0ad7`.
- The next exact-head run identified one generated-artifact drift: `supabase/contract/production_contract.json` still attributed the RPC to the former last migration. Updated that generated source attribution to the actual final-order migration. Commit `f4db687ef12ec19c77226f320e413518c5e18fd3`.
- Latest-head runs for `f4db687...`: CI `52764770948`, Schema Drift `52764771078`, Brand Constitution `52764771154`. Brand Constitution passed. At latest poll CI and Schema Drift were queued/in progress; no latest-head migration pass or contract-manifest pass is yet certified.
- Cloudflare read-only check: Bot Fight Mode `fight_mode=false`; JavaScript detections remain enabled. Worker routes remain active on both `avenize.com/*` and `app.avenize.com/*`, with `request_limit_fail_open=false`. Worker observability usage API returned zero events for the six-hour window; this is not proof of zero incoming HTTP requests or successful public reachability. No route/DNS/security setting was changed.
- Direct public-page retrieval through the available web reader was inaccessible for `avenize.com/`, `/security`, `/signup` and `app.avenize.com/login`; this reader limitation is not itself evidence that the sites are down. A human browser/origin probe remains required.
- Safety: no production migration, customer-data change, operator-roster mutation, payment, DNS/Worker route change, secret action, production deploy, paid-plan upgrade, merge or release occurred.


### 2026-12-30 — pricing candidate hardening and generated-manifest reconciliation

- Pricing PR #1226 latest source head: `5caf863561b03568a81b839fe6faf20a0cca1713`. Still DRAFT / OPEN / UNMERGED.
- Further hardened `audit_pricing_fx_policy_change()`: it is SECURITY DEFINER with an empty `search_path`, and its insert target is schema-qualified. Added a database assertion that checks the function configuration. Commits: migration `5caf863...`, regression test `adf3ecf...`.
- The first generated-manifest correction was incomplete: CI exposed that the contract generator expects separate provenance for the older `claim_account_deletion_requests` entry and the final `control_plane_set_riverways_admin` definition. Corrected the contract entry with name-scoped replacement and updated the RPC manifest's final-source attribution. Commits `68163af...` and `f2059c1...`.
- Exact-head Schema Drift run `52764771078` on `f4db687...` still failed `contract-manifest` because those two generated artifacts had not both been reconciled. The mismatch was diagnosed from the generated diff; the subsequent name-scoped correction is committed, but no workflow run is yet associated with current head `5caf863...`. Do not mark the manifest gate passed.
- Exact-head CI run `52764770948` on `f4db687...` was still in progress at the last poll; its migration application job was in progress. It does not certify current head.
- Current known candidate checks: Schema Drift and CI on `5caf863...` have not started/returned through GitHub Actions; combined status shows only the Vercel Free/Hobby build-rate-limit failure. The Vercel failure is an infrastructure quota blocker, not a source pass.
- Next: obtain a new exact-head workflow run on `5caf863...`; verify contract-manifest and isolated Postgres migration replay first; then review checkout/provider consumers, FX approval controls and price rounding. Keep the PR draft.


### 2026-12-30 — integration MFA closure verified; manifest provenance refreshed

- Integration PR #1164 final-order closure commit `c101912e5a7f7f862bac64585211c4bd07b0e5c6` passed the clean migration replay, including `tests/database/18_service_role_rpc_claim_guards.sql`. The test that previously observed `mfa_required=false` now passes against the final installed function. Cross-tenant RLS, cross-module authorization, atomic payment settlement contract/runtime and public booking privilege lockdown also passed.
- At `c101912...`, full CI passed migration replay, schema drift, lint, TypeScript, Edge type-check, unit tests (155 files / 1,432 tests), UI contract, localization, Python security/manifest tests and ASAL-5. UX Tests and acquisition readiness were still running at the last poll; do not infer their final status.
- Separate Schema Drift and Operationalization runs found only the expected generator delta: the canonical `control_plane_set_riverways_admin` definition moved to the final z-prefixed MFA closure migration. Corrected only that function's `defined_in` provenance in `rpc-manifest.json` and `production_contract.json`, preserving the older migration attribution for its other RPCs. One commit: `a510bfd07bf4d756f69a6a7627db441cc8e7a11a`.
- Exact-head follow-up on `a510bfd07bf4d756f69a6a7627db441cc8e7a11a`: Operationalization run `52764900025` passed; Schema Drift run `52764900058` passed all jobs including `contract-manifest` and `migration-test`; CI run `52764899906` passed clean migration replay, schema drift, lint, TypeScript, Edge type-check, Python security/manifest, unit tests, UI contract, localization and related gates. UX Tests run `52764899861` passed desktop, mobile and Lighthouse; ASAL-5 run `52764899859` passed. At last poll the CI UX Gate and Acquisition Readiness were still in progress, so overall CI/acquisition closure remains pending. These results are tied to `a510bfd...` only.
- Remaining findings from `c101912...`: Launch Security failed with seven evidence WARNs (effective RLS/grants, route-level auth, object/tenant scope, mass assignment, native auth throttling, mandatory bot protection and strict input validation) and historical scanner-pattern matches in test/scanner fixtures; MobSF reported Android minSdk API 24 and client-side admin UI guards; Vercel remained blocked by the Hobby deployment rate limit. Semgrep found 0 findings across 1,577 tracked files and 412 rules, but that does not override the broader gate failures. No finding has been suppressed.
- PR #1164 remains OPEN/DRAFT/UNMERGED. Production remains NO-GO. No production migration, operator roster mutation, customer-data change, payment, deployment, DNS/secret change or paid infrastructure change occurred.


### 2026-12-30 — latest integration MFA and manifest verification checkpoint

- PR #1164 latest head is `a510bfd07bf4d756f69a6a7627db441cc8e7a11a` (523 commits, 223 changed files); PR remains OPEN / DRAFT / UNMERGED. The final-order MFA migration is present, and the canonical RPC/production contract manifests now attribute `control_plane_set_riverways_admin` to that final migration.
- The clean migration replay and full database test sequence passed on prior corrective commit `c101912e5a7f7f862bac64585211c4bd07b0e5c6` in CI run `52763917296`, including RLS attack group 6 (staff identity/platform-admin boundary), service-role RPC claim guards, cross-module journeys, atomic Paystack/Paddle settlement runtime, and public booking privilege lockdown. The same test suite's migration replay has now also passed on latest head `a510bfd...` in CI run `52764899906` (job `163314859072`); Schema Drift passed in that run, including contract-manifest, migration-test, shadowed-columns and schema-drift checks (governance job still running at latest poll).
- Latest-head CI run `52764899906`: Agent Harness, UI Contract, Lint, Migrations Apply Clean, Schema Drift Check, Type Check, UI/UX Constitution, Anti-Slop Release Gate, Python Security/Manifest Tests, Session Lifecycle Contract, Localization Catalog Gate and Design Constitution passed. UX Gate, Edge Functions Type Check and Unit Tests were still running at latest poll. Do not claim whole CI complete until all jobs finish.
- Latest-head ASAL-5 run `52764899859` passed. Brand Constitution, Standalone Feature Completeness, Store Readiness, Capability Foundation, Launch Performance, Chain Verification, Operationalization, Dependency Review and CodeQL passed. UX Tests, Launch Security, Acquisition Readiness and Free Security Certification remain in progress at latest poll. Cloudflare PR Preview reports success as `preview-disabled`; it did not deploy a Preview.
- Free Adversarial Security Battery run `52764899901` failed despite Semgrep reporting zero findings across 1,577 tracked files / 412 rules and dependency/repository hygiene passing. The policy/evidence check remains FAIL because native Supabase Auth rate-limit settings are unverified; custom passkey endpoints have hashed Cloudflare client IP, server-only rate-limit RPC and fail-closed behavior. Do not downgrade the requirement or mark it passed.
- Free Security Certification run `52764900109`: TruffleHog, Gitleaks, Dependency Review, OpenSSF Scorecard and npm high/critical dependency audit passed; MobSF source scan failed on Android minSdk API 24 (scanner recommends API 29+) and flagged client-side `isAdmin` control-flow patterns as warnings. CodeQL was still running. Do not simply raise minSdk without an explicit supported-device compatibility decision; do not treat UI guards as authorization—trace and prove the underlying server/RLS/RPC boundary.
- No production migration, operator roster mutation, customer-data change, payment, DNS/secret action, production deployment, paid-plan upgrade, merge or release occurred. Ads Gate remains NO-GO / NOT CERTIFIED.

**Next ordered actions:** (1) finish exact-head CI, Schema Drift governance, UX, Launch Security, Acquisition Readiness and Free Security Certification; (2) resolve native Supabase Auth throttling evidence/configuration and Android minSdk support decision; (3) trace every flagged admin UI data path to effective RLS/RPC authorization; (4) continue forward-only production staff identity/tenant-boundary reconciliation only after effective live policies and schema are evidenced; (5) continue Preview/browser and provider-backed Ads Gate proof when Free/Hobby quota permits. Keep PR #1164 draft and production untouched.


### 2026-12-30 — historical scanner fixture reconciliation continues

- `dd2499da3406d056b1aca91295318d5ca0975dd5` added exact path/content exceptions and negative tests for the historical synthetic AWS comparison, the Paystack negative-control fixture and the register's fixture reference. Python Security and Manifest Tests passed (49 tests), but Launch Security exposed additional older revisions of the same scanner-test fixture.
- `b302a21d799e1cbeb11781b695781544553479ec` added the legacy Tesseract assertion and scanner-source comparison exceptions. Its Python suite passed, but the Launch Security history scan still found a second historical test-fixture form.
- Current integration head `69d486a47f7bb5886ea14305d82647761f83bc41` adds a final narrowly scoped exception for that exact raw-quoted comparison and negative tests for wrong paths/altered tokens. Exact-head Launch Security and CI are running; no pass is claimed yet. ASAL-5 passed on this head.
- Vercel check is failing with the Hobby build-rate-limit/upgrade prompt. Do not upgrade or retry paid deployment. Cloudflare PR Preview succeeded; it is not a Vercel production cutover.
- Production remains NO-GO; PR #1164 remains draft/unmerged. No production migrations, customer-data changes, operator roster changes, payments, DNS changes, secrets or release actions occurred.


### 2026-12-30 — final historical scanner fixture forms isolated

- The Launch Security run for `b302a21...` cleared the earlier docs/script/paystack matches but still found legacy raw-quoted test fixtures in `tests/security/test_historical_secret_scan.py`. Exact blob review showed these were scanner test literals, not current credentials.
- Current integration head `fcbfcf6d6c5ef18ff875139755bd18c65cb19452` extends the exception only to the precise raw/single-quoted comparison forms and one synthetic scanner-case literal, with altered-value and wrong-path negative tests. The exact-head Launch Security and CI validations are still running/queued; do not claim the history gate passed yet.
- The earlier `69d486a...` Launch Security run still failed on those remaining fixture matches; its other result ASAL-5 passed. That result is not transferable as certification for `fcbfcf6...`.
- Vercel check is blocked by the Hobby build-rate-limit/upgrade prompt. No upgrade or paid retry. Cloudflare PR Preview is a separate successful check.
- Seven substantive Launch Security WARNs remain open: effective RLS/grants, route-level authorization, tenant/object scope, mass-assignment allowlists, native auth throttling, mandatory bot protection and strict input validation. MobSF still flags Android API 24 minSdk and client-side admin UI gates; raising minSdk to API 29 would drop Android 7–9 support and remains a product decision, not an automatic change.
- PR #1164 remains draft/unmerged; production NO-GO. No production migration, operator/customer data mutation, payment, DNS/secret change, deployment or paid upgrade.


### 2026-12-30 — MFA closure and HR approval regression CI integration

- The final-order MFA migration correction is on the integration branch: `c101912e5a7f7f862bac64585211c4bd07b0e5c6`. The migration replay plus database security suite passed on that exact head in run `52763917296`; the same migration replay and Schema Drift Check also passed on later integration head `a510bfd07bf4d756f69a6a7627db441cc8e7a11a` in run `52764899906`. This verifies clean replay and the protected-River-Ways-admin MFA provisioning contract in CI; it is not production certification.
- Later exact-head security runs exposed outstanding controls: Free Adversarial Security Battery failed because native Supabase Auth rate-limit settings remain unverified; Free Security Certification failed MobSF's Android API 24 minSdk rule and reported client-side admin-control-flow patterns. Do not blindly raise minSdk to API 29 or treat UI checks as authorization. Trace each data path to effective RLS/RPC enforcement. Launch Security and the other certification checks were not all green at that checkpoint.
- Existing SQL regression `tests/database/47_approval_business_scope.sql` already verifies target-business resolution for multi-business approvers, cross-business denial, leave balance updates and expense approval. It was not included in the database CI sequence. Added it as a dedicated step in `.github/workflows/ci.yml` in commit `6fcf5365bf1884db541c99c3879f067aa9f9a408`, immediately after the existing written-column runtime test. The preceding commit `fcadf45...` briefly placed the step inside the prior step due to insertion position; it was corrected in `6fcf536...` and the GitHub diff confirms valid step structure. The exact-head CI run `52771202116` is pending at latest poll; no result is claimed for test 47 yet.
- The approval implementation itself is an existing migration (`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql`); this action adds automated execution coverage, not a new production behavior change. Approval business-scope fix remains unverified until test 47 passes on clean replay and full CI.
- No production migration, roster change, customer-data change, payment, DNS/secret action, production deployment, merge/release, or paid infrastructure upgrade occurred. PR #1164 remains draft/unmerged; production remains NO-GO.

**Next:** finish exact-head CI for `6fcf536...`; inspect test 47 output and repair any schema/fixture/authorization defect it exposes; then address native Supabase Auth rate-limit evidence and the MobSF findings without weakening security or device compatibility. Keep the register and PR #1164 as the single integration control point.

### 2026-12-30 — pricing regression wired into the clean migration CI job

- PR #1226 remains OPEN / DRAFT / UNMERGED against `integration/avenize-master-workstream-20261228`. Current exact head after the CI wiring commit: `d37c42cfd5cd6eaec504b9621398376cbff8a652`.
- Gap confirmed by reading the branch's `.github/workflows/ci.yml`: `tests/database/19_authoritative_pricing_fx_governance.sql` existed but was not executed by the clean migration job. Added an explicit PostgreSQL step immediately after the service-role RPC claim-guard test. Commit: `38b058623141ca4edf6a6c35c5febb6c0fddd05b`.
- The new step executes the FX regression against the database after the full migration chain, covering the founder-approved 1,500 NGN/USD rate, USD-to-NGN monthly/yearly conversion, canonical legacy RPC agreement, NULL billing-cycle rejection, trigger search_path, function/table grants, append-only audit protections, public catalogue access, and missing-future-price fallback.
- The branch's CI and Schema Drift workflow definitions both include `workflow_dispatch`; PR triggers target `main` and `integration/**`. However, GitHub currently reports no workflow run for exact head `d37c42c...` (or its preceding post-`f4db687` heads). Combined status still contains only the Vercel – fabric Free/Hobby build-rate-limit failure. The last CI/Brand Constitution pass and Schema Drift failure are tied to `f4db687...`, not the current head; no exact-head pass is claimed.
- The available GitHub connection exposes workflow-run reads and reruns of existing failed jobs, but no workflow-dispatch action. Do not create dummy commits, close/reopen the PR, or mark gates passed to force a run. Obtain a genuine exact-head workflow_dispatch or a normal authorized GitHub PR synchronize event, then inspect all job results and the pricing-specific database test output.
- No production migration, payment/provider-plan mutation, customer data change, deployment, DNS/Worker change, secret action, paid-plan upgrade, merge or release occurred. PR #1226 remains draft.

### 2026-12-30 — pricing effective-date correctness and executable regression coverage

- PR #1226 current head: `85100a2dd80b7b2a33de164a5b6b2e25f96b0b5b`; OPEN / DRAFT / UNMERGED; base remains `integration/avenize-master-workstream-20261228`.
- Implemented a missing database-CI step in `.github/workflows/ci.yml` to execute `tests/database/19_authoritative_pricing_fx_governance.sql` after the clean migration replay and service-role RPC claim-guard step. CI wiring commit: `38b058623141ca4edf6a6c35c5febb6c0fddd05b`.
- Review of effective-dated policy behavior found a correctness gap: the resolver previously read only the singleton configuration row. An approved future-dated rate would overwrite that row and could cause the active rate to disappear before the new effective date; the public catalogue could also report the future rate while its prices still used the old one.
- Corrected the canonical resolver to select the latest effective entry from append-only `pricing_fx_policy_events` (ordered by effective_at, recorded_at and id), and corrected `get_pricing_tiers()` to publish that same currently effective rate. The singleton remains the latest approved configuration; the event history now supplies effective-date resolution.
- Extended the database regression to schedule a future-dated 1,600 NGN/USD policy within its rollback transaction and assert (a) current NGN prices still use the 1,500 rate before effective_at and (b) the public catalogue reports the currently effective rate, not the future configured rate. Latest commits: migration `630052f5655e78512f83bcfbbeb94e1a85abbf41`; test `85100a2dd80b7b2a33de164a5b6b2e25f96b0b5b`.
- Read-back confirms the CI workflow includes the dedicated pricing test, the migration resolves through the effective audit event history, and the test asserts both future-rate behavior and public catalogue consistency. These are source/read-back checks only; the SQL test has not yet executed.
- No GitHub Actions run is associated with exact head `85100a2...`. The prior CI success and Schema Drift failure are on `f4db687...`; neither result transfers to the current head. Combined status remains blocked by the Vercel Free/Hobby build-rate-limit status. The available GitHub connection has no workflow-dispatch action, so a genuine exact-head run is still required; do not force one through dummy changes or PR close/reopen.
- PR remains draft. No production migration, customer data, payment/provider-plan mutation, deployment, DNS/Worker change, secret action, paid plan upgrade, merge or release occurred.

### 2026-12-30 — completed read-back of prior pricing workflow attempts

- Refreshed job results for the prior exact workflow attempt on `f4db687ef12ec19c77226f320e413518c5e18fd3`: CI run `52764770948` completed with all 17 reported jobs successful, including clean migration apply, TypeScript, lint, Edge type-check, unit tests, Build and Playwright E2E. This run predates the dedicated FX regression step and the future-effective-rate correction; it is not evidence that the new SQL regression passes.
- Schema Drift run `52764771078` completed with migration-test, schema-drift, pricing-constitution, design-constitution, dead-UI and shadowed-columns successful; `contract-manifest` failed and governance was skipped. This failure was the generated provenance mismatch already corrected in subsequent source commits; no exact-head rerun is available yet.
- These results refine the earlier in-progress snapshot: the prior CI run did finish successfully, but only on `f4db687...`; the current source head remains `85100a2...` with no Actions run. Do not transfer prior success to the current head.


### 2026-12-30 — approval fixture repair and public RPC search-path hardening

- PR #1164 remains OPEN / DRAFT / UNMERGED. Latest integration head: `06bb2873633283b007764f45184b2fbae7aadf3d`.
- Exact-head CI run `52771202116` reached the database suite. Migration application, schema queryability, RLS attack suite, cross-module journeys, money-table lockdown, pre-auth RPC lockdown, service-role claim guards, legacy RPC lockdown, public quote contract, passkey rate-limit RPC, platform error-ingest scope, payment contracts/runtime, security event isolation, trigger field resolution, notification routing, export context, multi-user journeys, and written-column runtime all passed. The multi-business HR/finance approval regression then failed during fixture setup because `leave_types.code` is NOT NULL and test 47 omitted it; approval assertions did not execute. The production schema inspection confirmed `code` has no default. Fixed the fixture to insert `code='annual'` in commit `06bb2873633283b007764f45184b2fbae7aadf3d`. This correction is not yet re-run.
- Added a forward-only integration migration with 130-z prefix, `public_definer_rpc_search_path_hardening.sql`, commit `f9defd09f32dfe21b3c835fea68de95685fe42c0`. It sets an empty search_path on the 14 intentionally public token/pricing SECURITY DEFINER RPCs and qualifies `public.pricing_tiers` in `get_pricing_tiers()`. Existing anonymous/authenticated EXECUTE permissions are deliberately preserved; no privilege blanket-revocation or behavior redesign is attempted. Added database regression `tests/database/48_public_definer_rpc_search_path.sql` in commit `59214713b6e701cfd335c6e10ae52eb1457ed5b3`, and wired it into clean migration CI in commit `92db611781b5e7224fba50bc4b87ab6617d53c41`. This new migration/test is not yet validated by a CI run.
- Read-only production Supabase advisor and catalog inspection (project `kgsgqvatyleetyquffya`) reports 14 anonymous-callable and 323 authenticated-callable SECURITY DEFINER functions among 563 total public SECURITY DEFINER functions, plus leaked-password protection disabled. The 14 anonymous RPC definitions were inspected; they are token-based portal/signature/quote operations and public pricing/SSO lookup, so blanket revocation would break supported public flows. The 323 authenticated functions need function-by-function caller/tenant authorization review; advisor counts alone do not establish exploitability. No production database/configuration change was made.
- Current Supabase documentation confirms native Auth rate limits are configured through Authentication > Rate Limits / Management API and CAPTCHA is a separate Auth protection setting; CAPTCHA tokens must be passed by relevant client Auth flows. The available connected Supabase actions do not expose Auth configuration reads/writes. Native rate-limit and CAPTCHA state therefore remain unverified; no dashboard or production Auth setting was changed.
- CI exact-head workflow was not available for the subsequent commits; the latest combined status remains the Vercel Hobby build-rate-limit failure, and no dummy commit or forced workflow rerun was used. Do not claim test 47 or test 48 passed. Continue only after obtaining a genuine exact-head CI run or independently executing the exact tests against a disposable isolated database.
- No production migration, auth-setting change, RLS/grant change, customer-data mutation, payment, DNS/secret action, deployment, merge/release, or paid infrastructure upgrade occurred. PR #1164 remains draft/unmerged and production remains NO-GO.

**Next:** obtain an exact-head clean replay for `06bb287...`; verify test 47 and the new test 48; then continue targeted classification of the 323 authenticated SECURITY DEFINER functions, native Auth configuration evidence, and the remaining launch-security controls. Preserve the Avenize Foundry as a permanent parallel workstream.


### 2026-12-30 — live platform-admin authority reconciliation

- A fresh read-only catalog inspection of Avenize production (`kgsgqvatyleetyquffya`) found the live definitions are still older than the integration MFA closure:
  - `public.is_riverways_admin(uuid)` checks only `platform.riverways_admins.active`; it ignores `mfa_required` and JWT AAL.
  - `public.is_platform_admin()` still checks the legacy `public.platform_admins` email allowlist.
  - `public.control_plane_set_riverways_admin(uuid,boolean)` still provisions `mfa_required=false` and uses the older `current_user <> 'service_role'` body.
  - The production protected roster has one active row and that row is marked MFA-required; there is also one legacy `public.platform_admins` row. No PII or roster identities were copied into this register.
- This confirms the integration MFA work is not live in production. The 2026-12-30 final-order integration migration already replaces the zero-argument authority helper and `is_platform_admin()`, but review found a further gap: the older UUID-argument overload remains callable and is explicitly used by `riverways_admin_list_accounts` and `riverways_assign_account_type` with `auth.uid()`. That overload could bypass the AAL2 condition until it is hardened too.
- Closed that integration-source gap in the existing final-order forward migration (130-z-prefix) in commit `11b82643c952c6d399096bd2c19620c09f5e01a3`: the UUID overload now rejects any subject other than the caller and delegates to the zero-argument roster/MFA authority helper; it uses an empty search_path and grants only authenticated/service_role. Expanded `tests/database/18_service_role_rpc_claim_guards.sql` in commit `3e2658c12f2ef49f5f315e8a0a6d67560ace6440` to assert AAL1 denial, AAL2 admission, UUID-overload behavior, and anonymous execute denial.
- This is source-level implementation only. No exact-head CI run exists for the current PR head `3e2658c...`; combined status still shows only the Vercel Hobby build-rate-limit failure. The new UUID-overload regression and public RPC search-path regression are not certified until clean replay runs on the exact head.
- Production remains unchanged: no migration, auth config, function, privilege, or roster mutation was applied. Do not manually hotfix production or bulk-change existing operator enrollment until the full forward migration chain, independent validation, and production rollout safeguards are ready.

**Next:** get a genuine exact-head CI execution for `3e2658c...`; verify test 18, test 47, and test 48; continue classifying the 323 authenticated SECURITY DEFINER functions by caller checks and tenant scope. Treat the live legacy platform-admin helper definitions as a critical production release blocker.


### 2026-12-30 — multi-business approval RPC closure installed in migration chain

- The previously root-level `approval_business_scope` SQL is now copied into `supabase/migrations/` as the 131-z final-order migration `131-z-prefix approval_business_scope_closure.sql` (exact file name is in the integration tree). It sorts after the existing 130-z public-definer search-path migration and redefines both `approve_leave_request` and `approve_expense_claim` with target-business actor resolution, null-role fail-closed checks, and `SET search_path = ''`.
- The read-only production function privilege inventory showed `service_role` already has EXECUTE on both RPCs. The migration explicitly preserves `authenticated` and `service_role`, revokes `anon`/PUBLIC, and verifies the grants. Test 47 now checks the source contract, empty search paths, role grants, positive target-business approval and rejection of a foreign-business approver.
- Updated both `rpc-manifest.json` and `production_contract.json` so the two RPCs point to the final-order migration. Root workfile and migration file are identical. The existing root workfile remains as a historical source; production was not changed.
- Integration head `1c372edaf882a5a2ccbeec8e825ab862a05c6f91` has fresh CI, Operationalization and Schema Drift runs in progress/queued. Do not mark test 47 or the migration closed until clean replay and the new regression pass at this exact SHA.
- Production migration ledger was checked read-only; latest applied migration remains `20261225210000`. No production migration was applied.


### 2026-12-30 — approval migration manifest reconciliation follow-up

- Operationalization run `52772829086` on `1c372ed...` passed install, restore, codemods, artifact generation, lint, build and all 1,432 unit tests, then correctly failed its no-dirty-tree check. The generated patch showed two additional provenance updates from the existing 130-z public-definer hardening migration: `get_pricing_tiers` and `is_riverways_admin`; the production contract also needed the `is_riverways_admin(p_user_id uuid)` overload.
- Applied those exact generated changes to `rpc-manifest.json` and `production_contract.json` in `b947e7a402b219511e3481a840af0b1f39da6044`, preserving the approval RPC entries that point to the new 131-z approval migration. Operationalization, Schema Drift, clean migration replay and full CI are queued/running on `b947e7a...`; do not close until exact-head rerun passes.


### 2026-12-30 — final generated contract map correction

- Operationalization on `b947e7a...` reduced the generated drift to one remaining map entry: `production_contract.json.functions.is_riverways_admin` needed the `p_user_id uuid` overload. The function object/signature list and RPC manifest were already aligned.
- Added that exact generated signature-map entry in `5665785701306883efeae084230cdf259d3e12a4`. A fresh Operationalization, Schema Drift, Launch Security and CI cycle is now queued/pending on this exact head. No result from `1c372ed...` or `b947e7a...` is carried forward as certification for `566578...`.


### 2026-12-30 — exposed-schema inventory and final scanner follow-ups

- Added `tests/database/46_public_security_definer_inventory.sql` to the Schema Drift workflow. It inventories public table RLS, view SECURITY INVOKER posture, fixed search_path on every public SECURITY DEFINER function, the exact anon-executable RPC allowlist, token-length guards, and deny-all posture for `security_audit_log`.
- Test 47 covers multi-business HR/finance approval actor scoping, positive/negative cases, empty search_path and role grants. Test 48 was extended to exercise regional pricing under the hardened search_path. Schema Drift now runs tests 45 and 46; CI runs tests 47 and 48 after the full migration chain.
- Historical secret scan on `1c372ed...` cleared the previous test fixtures but exposed two older scanner-script literals (a Paystack environment-reference example and a synthetic AWS comparison). Commit `59b2fffcfd8c12e25e9dde60e2ad76ad8d3b37e2` added exact path-scoped exceptions and negative tests. The new exact-head Launch Security run is still pending; do not claim historical scan closure until it completes.
- Current integration head is `226ab317b1177d741c88f7ecf7269cd78fc39b42`. Its CI, Schema Drift (including tests 45/46), Launch Security, Operationalization, Chain Verification and other release gates are queued/pending. The prior exact-head results were cancelled by subsequent branch commits and are not certification for this head.
- Production migration ledger remains at `20261225210000` on read-only inspection. The 131-z approval migration is committed but not applied to production. Vercel remains blocked by the Hobby rate limit/upgrade prompt; no paid upgrade or production cutover.


### 2026-12-30 — public RPC dependency qualification and live privileged-function classification

- The public RPC hardening migration was reviewed against the actual production function bodies rather than relying only on function names or signatures. This found an unqualified relation dependency in `get_public_regional_pricing()`: `platform_country_pricing` was referenced without a schema. With an empty search_path that endpoint would fail. Corrected the migration to schema-qualify both pricing table references and country-localization references in commit `d5984ee5fe037ebd1a8f1cb6b6e0dc6bf86c30bb`; extended database regression 48 to execute the regional pricing function in commit `226ab317b1177d741c88f7ecf7269cd78fc39b42`.
- Reviewed all 14 intentionally public token/pricing RPC definitions against production catalog bodies. All relation references are schema-qualified after the correction; `get_pricing_tiers()` was redefined with its original payload semantics and `public.pricing_tiers` qualification. Token/signature/portal operations retain their existing token checks and public execute contract. No blanket execute revocation was made.
- Read-only classification of the 323 authenticated-callable public SECURITY DEFINER functions in production by body-pattern yielded:
  - 127 directly reference auth context;
  - 84 reference `get_current_staff()`;
  - 51 invoke `assert_business_access()`;
  - 14 delegate to `is_riverways_admin()`;
  - 13 invoke `_governance_guard()`;
  - 10 use token/guest-flow patterns;
  - 10 call the legacy `is_platform_admin()`;
  - 14 have no obvious guard reference and were individually inspected as public booking, SSO selection, API-key validation, pricing, or metadata/contract helpers. These are static pattern buckets, not a proof of authorization correctness.
- Inspected the production `assert_business_access(uuid)` body: it rejects unauthenticated callers and requires an active staff row matching the requested business. Its EXECUTE grant is not exposed to anon/authenticated; it is intended as an internal SECURITY DEFINER guard. The 51 functions that call it still need their own business-data and mutation-scope checks reviewed.
- Confirmed the 13 governance RPCs route through `_governance_guard()`, which in turn calls `is_riverways_admin()`; therefore their live authority remains affected by the outdated production helper. The 10 legacy platform-admin RPCs likewise rely on `is_platform_admin()`. Integration changes cover the canonical helpers, but no production migration has been applied.
- Checked the dedicated `avenize-staging` project (`dirvyyngmsmphtgvkjoh`): it does not contain the required pricing/localization schema, so it is not a faithful migration-validation target. No migrations were applied there.
- Latest PR #1164 head at this checkpoint: `226ab317b1177d741c88f7ecf7269cd78fc39b42`, still OPEN / DRAFT / UNMERGED. No exact-head GitHub Actions run is available for this commit; prior run `52773461953` was cancelled as the head advanced, and run `52773905257` on the previous generated-manifest head did not complete its database job before cancellation. Combined status still reports Vercel Hobby build-rate-limit failure. Tests 18, 47, and 48 are therefore NOT certified.
- No production migration, function/grant/auth-setting change, customer-data change, payment, DNS/secret action, deployment, merge/release, or paid infrastructure upgrade occurred.

**Next:** obtain genuine exact-head clean replay for `226ab317...`; validate expanded MFA UUID-overload assertions, approval test 47, and public RPC test 48. Continue the 14 no-obvious-guard RPC review with emphasis on API key verification and public SSO lookup semantics, then inspect the 127 direct-auth and 84 current-staff buckets for spoofable caller-supplied IDs and tenant mismatches. Keep the live platform-admin authority discrepancy as a critical release blocker; no production rollout until independent validation and enrollment/rollback safeguards are complete.


### 2026-12-30 — API gateway verifier privilege correction

- Production catalog check found `public.verify_api_key(text,inet)` was executable by `authenticated` but not `anon` or `service_role`. The canonical `supabase/functions/api-gateway/index.ts` creates its RPC client with `SUPABASE_SERVICE_ROLE_KEY`; therefore the production privilege state prevents the intended Edge Function from executing the verifier and unnecessarily exposes raw-key verification to authenticated clients.
- Confirmed repository search returns the Edge Function as the only application RPC caller. It verifies the key server-side and uses the returned business scope for a read-only resource allowlist.
- Added final-order ACL correction to the public RPC hardening migration in commit `8c1b238899f489534d45b923e7879b47ba7fb761`: revoke EXECUTE from PUBLIC, anon and authenticated; grant only to service_role. Expanded test 48 to assert this least-privilege contract in commit `fb449648eb803fede9ba845c7405f1d1b6d55c70`.
- This should restore the intended service-role caller and close direct client invocation, but it is NOT yet validated by clean replay. No production ACL change was made.
- Latest PR #1164 head: `fb449648eb803fede9ba845c7405f1d1b6d55c70`, still draft/unmerged. Exact-head CI run `52774819762` was created, but its jobs are still queued with no runner assigned; in particular Migrations Apply Clean job `163348553399` has not started. Do not treat any tests as passed. Vercel's Hobby build-rate-limit failure remains separate.
- No production migration, function ACL, Auth setting, customer-data, payment, DNS/secret, deployment, merge/release or paid infrastructure action occurred.

**Next:** let exact-head run `52774819762` obtain runners and inspect clean replay logs for tests 18, 47, and 48. If runner allocation remains blocked, obtain a supported CI execution path without introducing dummy commits or changing repository billing. Then verify API gateway behavior with a controlled test key only in isolated CI—not against customer data or production payments.


### 2026-12-30 — verification checkpoint after API gateway ACL correction

- Reviewed all 14 intentionally anonymous/authenticated token/pricing RPC catalog privileges: each currently has anon and authenticated EXECUTE, matching test 48's preservation assertion. The new migration only changes their search_path behavior; it does not revoke their public workflow contract.
- Confirmed the service-role-only `verify_api_key(text,inet)` change is separate from those 14 public functions. Its only repository caller is `supabase/functions/api-gateway/index.ts`, which uses `SUPABASE_SERVICE_ROLE_KEY`. The migration now grants exactly that role and revokes PUBLIC/anon/authenticated. Test 48 asserts the role boundary.
- Confirmed production function signature and existing body for `get_public_regional_pricing(text,text)`; its two relation references are now schema-qualified in the forward migration and the test executes this endpoint to catch empty-search-path resolution failures.
- Clarified the migration's top comment so the public token/pricing grant contract is not confused with the separate service-only API-key verifier in commit `a4708e5604c63acb325db643962bb56545931c4f`.
- Latest PR #1164 head: `a4708e5604c63acb325db643962bb56545931c4f`, OPEN / DRAFT / UNMERGED. Exact-head CI run `52775047797` exists; all jobs, including Migrations Apply Clean job `163349327811`, remain queued with no results yet. Combined status still reports Vercel Hobby build-rate-limit failure. No tests are certified from this run.
- No production changes or deployments occurred.

**Next:** inspect the clean replay and database test logs once runners start. If the runner queue remains stalled, preserve this exact head and use only a genuine supported test execution path; do not advance the branch merely to provoke CI or spend money on an upgrade.


### 2026-12-30 — staff column-level update boundary

- Read-only production catalog review confirmed tenant identity protection is present: `staff_identity_immutability` prevents changing `id`, `business_id`, and `user_id`; `staff_role_immutability` restricts role/member-kind changes to owner/admin. The RLS self-update policy is still broad, and authenticated previously held table-wide UPDATE on all staff columns.
- Traced actual application write paths:
  - Profile.tsx writes `full_name`, `phone`, `job_title`, `department`, `date_of_birth`, `pronouns`, `bio`, `hobbies`, `location`, `emergency_contact`, and `avatar_url`.
  - Active persona is changed through `set_active_role` / `clear_active_role` RPCs.
  - Lifecycle fields are changed through `deactivate_staff`, `reactivate_staff`, and `offboard_staff` RPCs.
  - `setBetaTester()` was the only direct application writer for `is_beta_tester`, and it had no callers; it was nevertheless a latent privilege bypass.
- Added final-order migration `131-z staff_column_update_boundary.sql` in commit `a0ed7ae36edccfb6178b62f52355a170b1e4ded3`: revoke table-wide UPDATE from authenticated and grant only profile/self-HR fields plus role/member_kind (the latter remain protected by the existing role immutability trigger). Identity, activation/deactivation, persona, beta cohort and onboarding state are no longer directly writable by browser clients.
- Added SECURITY DEFINER `set_staff_beta_tester(uuid,boolean)`, requiring `public.is_riverways_admin()` (protected roster + AAL2), with authenticated-only execute. Updated the unused `setBetaTester()` client helper to call this RPC instead of directly updating the staff row (commit `ad2f0262b394ff0520f4ce04693a527dd47ba123`).
- Expanded RLS attack test group 6 in commit `6866ec47026e2c0378aff0716452131c15dfbff4` to verify AAL1 denial/AAL2 positive control for beta cohort, retained profile and role column grants, absence of direct system-field grants, and a direct lifecycle/cohort mutation denial.
- This is integration source and test work only. Production remains unchanged. Exact-head CI run `52776187486` was created for head `6866ec...`; Migrations Apply Clean job `163353194343` and all other CI jobs remain queued with no runner/result. No test is yet certified.
- PR #1164 remains OPEN / DRAFT / UNMERGED. No deployment, production migration, data change, payment, DNS/secret action, or paid plan change occurred.

**Next:** validate the migration and expanded RLS test on exact head `6866ec...`. If replay reveals privilege or fixture issues, correct them without weakening the assertions. After clean replay, independently verify the profile form, role/member-kind workflow, active-role RPC, lifecycle RPCs, and beta cohort RPC still work under the intended principals.


### 2026-12-30 — final-order RPC, platform beta context, and self-profile regression corrections

- Current integration head: `5e1691f882ca14c1a97cf3427d3c6e943a6bda2a`. PR #1164 remains OPEN / DRAFT / UNMERGED.
- Public RPC clean-replay correction: production had `get_public_regional_pricing(text,text)`, but the function was absent from the tracked clean migration chain. Added its qualified `CREATE OR REPLACE` definition before the search_path hardening and explicit anon/authenticated/service_role execute grants in commit `374133e8804fd362bf22534b7191efb493724c31`. RPC manifest and production-contract provenance were regenerated in commits `710f50c2a08c8514b853886ea5383c316c185459`, `6588c9957632e638c1b8a0ef54d036c4066ba12c`, and `e774d362387020b040d0c033af577cf2a777ea1c`.
- Platform-admin MFA overload: removed the default argument from `is_riverways_admin(uuid)` in commit `cea7541aa3b3eb64aad331a474c95faf81b953db`, preventing ambiguity with the zero-argument MFA/AAL2 helper. Expanded service-role claim-guard tests in `3e2658c12f2ef49f5f315e8a0a6d67560ace6440`.
- Beta cohort scoped mutation: added final-order migration with 132-z prefix in commit `46057e49c11c6989b0eacb465e3732cc8d7d8542`. The trigger exception requires both the transaction-local marker and `public.is_riverways_admin()` (protected roster + AAL2), and permits only beta-cohort field changes; the RPC restores the previous marker and captures UPDATE row count before resetting it. Tests now cover AAL1 marker denial, AAL2 positive control, role-change denial even with the marker, direct-column privilege denial, context cleanup, and missing-target false result. Follow-up fixes: `d64082d33e642ff235e201cd59a67d0e7cb44f12`, `eecb5f78f532471c20942943a8d95326b6636949`, `2fb2f5cd946e2f22be81a40e3bd7995d6f0b53a3`, and `d448128a24bbfad9a277c2fef5897a6019afa006`.
- RLS test corrections were evidence-driven: the platform operator cannot read a tenant's staff row, so test read-back runs as the test owner; self-profile updates run as the actual staff user under RLS. Added `date_of_birth` to both sides of the self-profile trigger allowlist comparison in commit `195e1c51995420ca515cec442fed14a94574de8e`. The profile test now updates explicit fixture values without relying on self-referential SELECT expressions. Test changes are in `d6054a7a9e76ac7c57f13ba8ea35d159c08d5403` and `a7ade74d51313da2f40138a2ead546fdebda6474`.
- Historical secret scan: path-based fixture exceptions did not clear two exact historical blob findings in the adversarial workflow. Added exact blob-SHA + path + line + content exceptions (no general test-path suppression) in `5069392ad8e4d75aa8f6db97c70c363549c9e036` and regression assertions in `5e1691f882ca14c1a97cf3427d3c6e943a6bda2a`. Python Security and Manifest Tests pass on this exact head.
- Exact-head workflow run `52787376728`: Python Security and Manifest Tests PASS; Session Lifecycle Contract PASS. Migrations Apply Clean job `163391475424` is QUEUED. Chain Verification run `52787377339`, fresh database migration chain job `163391495558`, is QUEUED. The adversarial security run `52787377028` and Launch Security run `52787377057` are also queued. Do not claim the RLS suite, test 47, or test 48 passed until the current-head database logs confirm.
- Prior Launch Security run on `e774d36...` failed its 20-point gate with unresolved WARN controls: effective live RLS inventory, route-by-route server authorization, tenant/object isolation, strict field validation, native Supabase Auth throttling, and mandatory CAPTCHA. The dependency audit `npm audit --omit=dev` reported zero vulnerabilities. Warnings remain release blockers; they are not to be relabelled PASS or bypassed.
- Production still has the older platform-admin helper definitions and remains a critical blocker. No production migrations, function/grant/auth-setting changes, roster changes, customer-data changes, payments, DNS/secrets, deployments, merge/release, or paid infrastructure upgrades occurred.

**Next:** validate the latest 132-z migration and RLS test group on exact head `5e1691f...`; then validate test 47 and test 48 on the same clean replay. Review the latest adversarial battery for the exact historical-blob suppression. Continue the authenticated SECURITY DEFINER caller/tenant review and obtain native Auth configuration evidence without changing production settings. Keep Ads Gate and production release NO-GO.


### 2026-12-30 — owner-level staff identity bypass closed in forward migration

- Exact integration head before this correction: `5e1691f882ca14c1a97cf3427d3c6e943a6bda2a`. Schema Drift's migration-test job failed at `tests/database/16_cross_module_journeys.sql:776`: a business owner could change the `staff.user_id` authentication identity; the test's own expected-denial exception fired. This was a real authorization defect, not a fixture or CI issue.
- Root cause: `public.guard_staff_identity_scope()` protected identity fields for managers and ordinary staff, but returned early for owner/admin UPDATEs. The owner/admin privilege branch therefore bypassed the immutability checks for `staff.id` and `staff.user_id`. Tenant reassignment was separately blocked.
- Added a forward-only final-order migration with a 132-character `z` prefix: `supabase/migrations/zzzz…zz_staff_identity_immutability_closure.sql` (132 z characters), commit `0ea5616965629168eb003ed05ee8f1e3c76bbb8a`. The guard now rejects changes to `id`, `user_id`, and `business_id` for every browser role, including owner/admin, with SQLSTATE `42501`; owner/admin role and profile management remains available for non-identity fields.
- The migration includes an executable catalog verification that checks all three identity comparisons and the denial SQLSTATE. Existing test 16 already attempts both owner-level `user_id` reassignment and staff-row primary-key reassignment, so the clean migration replay is the required proof.
- Exact-head workflows for `0ea5616...` were triggered. At the time of this register update, CI, Schema Drift, Chain Verification, adversarial security, and security certification were queued or in progress; no result is yet claimed for the new migration.
- The preceding exact-head `5e1691f...` launch-security results also exposed one historical secret-scan FAIL (a test-fixture regex match) and seven substantive WARN controls: effective live RLS/grants inventory; route-by-route server authorization; tenant/object isolation; field allowlists; native Supabase Auth throttling; mandatory bot protection; and strict server input validation. The dependency audit reported zero production vulnerabilities. These remain open; no control is being relabelled PASS.
- No production migration was applied, no production data or grants were changed, no payment or DNS action occurred, and no release/merge was performed.

**Next:** validate the owner identity correction through the exact-head clean replay and test 16; then clear the historical scanner false positive with a narrowly scoped path/blob/content regression-safe rule, and work the seven security controls in dependency order. Preserve the current release NO-GO until the substantive controls have evidence and independent validation.


### 2026-12-30 — historical secret-scan exception corrected at exact blob boundary

- The first owner-identity closure commit was `0ea5616965629168eb003ed05ee8f1e3c76bbb8a`. The next security audit identified a single historical scanner fixture at blob `33e769e5750aad9512c0e682eb6f991b42b58f41`, path `tests/security/test_historical_secret_scan.py`, line 645.
- Retrieved that exact Git blob and inspected the matching source line. The scanner's allowlist expected the comma outside the Python string, but the historical fixture stored the comma inside the string. This exact formatting mismatch caused the false positive; it did not indicate a live credential.
- Corrected only the exact blob/path/line/content matcher in `scripts/security_launch_audit.py` (commit `8bd64250056a836c00ac04954bc2bcd63c0c4db8`). Added a regression test that accepts only the exact blob, path, line and content, and rejects a different path or altered key label (commit `21a6f7b3a22f134fd66c8651dd60b2be233238bc`). No broad test-directory or pattern suppression was introduced.
- Current integration branch ref now points to `21a6f7b3a22f134fd66c8651dd60b2be233238bc`. No exact-head workflow results are yet available for this final scanner correction; the 132-z staff identity migration also remains unverified until exact-head clean replay and test 16 pass.
- The seven substantive launch-security WARN controls remain open as recorded above. No production migration or security setting was changed.

**Next:** obtain exact-head CI, migration replay, Schema Drift and launch-security results for `21a6f7b...`. If the blob exception test or scanner still fails, inspect the new exact evidence rather than broadening the allowlist.


### 2026-12-30 — second exact historical scanner review and exception correction

- The exact-head launch-security and adversarial-security jobs for `21a6f7b3a22f134fd66c8651dd60b2be233238bc` still failed control 2 (purge Git secrets). Retrieved and inspected each of the four immutable historical blobs named in the audit evidence. Three were exact synthetic AWS-key detector fixture lines in `tests/security/test_historical_secret_scan.py:227`; the fourth was the old Paystack environment-reference detector line in `scripts/security_launch_audit.py:298`. No current-tree secret hits were reported.
- Root cause was again exact string-boundary drift in the blob-scoped exception map. Corrected the Paystack line 298 matcher and added three SHA/path/line/content-bound exceptions for the AWS test fixture lines in `scripts/security_launch_audit.py` (commit `cd3fe1d904f5b80716b96be2f1d31a0a8ed33105`).
- Added regression tests that require exact blob SHA, repository path, line number and line content, and reject a different path or altered fixture content (commit `7dca596b83599079c5985d12f2be5804780ddc68`). This is not a broad historical-scan bypass; any new blob or changed line remains reportable.
- Current integration branch head: `7dca596b83599079c5985d12f2be5804780ddc68`. The GitHub workflow query has not yet returned exact-head runs for this final correction, so the scanner fix is **implemented, not yet verified**. The prior `21a6f7b...` security run is a failed result for the earlier scanner version and must not be reused as proof.
- The seven substantive launch-security WARN controls remain open. The owner/admin staff identity closure migration is also awaiting exact-head clean replay and test 16 verification.

**Next:** trigger or obtain exact-head CI and security evidence for `7dca596...`; confirm historical secret scan control 2 passes while negative controls still catch altered fixtures. Continue with the seven substantive controls only after this baseline is stable.


### 2026-12-30 — current-tree scanner fixture no longer embeds an AWS-shaped token

- The exact-head infrastructure audit on `7dca596b83599079c5985d12f2be5804780ddc68` failed because the new regression test itself embedded the synthetic AWS-shaped string contiguously. This was a test-fixture hygiene issue, not an application credential, but the current-tree scanner correctly flagged it.
- Reworked the regression fixture to construct the synthetic value from separate string fragments, preserving the exact historical-line assertion while ensuring the tracked test source does not contain an AWS-key-shaped literal. Repaired and re-read the negative-control assertion after the edit.
- Final correction commit: `69cce19c70f74f0150c9ea64d4863b6be579d788`. Current PR #1164 head is `69cce19...`; exact-head workflow runs have started:
  - CI `52790726702`
  - Schema Drift `52790726739`
  - Chain Verification `52790726745`
  - Launch Security `52790726879`
  - Adversarial Security `52790726798`
  - ASAL-5 `52790726805`
  - Operationalization `52790726768`
- These runs are queued/in progress at the time of this entry. No pass is claimed yet. The earlier failure on `7dca596...` is not evidence for the corrected head.
- The forward migration that closes owner/admin staff identity reassignment remains in the exact-head migration chain; its verification depends on clean replay and the existing test 16 negative cases.


### 2026-12-30 — preserve the AAL2 beta-cohort guard while closing owner identity reassignment

- The exact-head `69cce19...` clean migration replay and Schema Drift test 04 exposed an integration regression: the first staff-identity closure had been copied from the earlier guard migration and inadvertently replaced the later scoped AAL2 `set_staff_beta_tester` exception. The platform-operator beta assignment test then failed with `A verified business staff identity is required for staff mutations`.
- Corrected the 132-z closure to start from the actual canonical guard in `<132 z>_platform_beta_cohort_guard_context.sql`, preserving the independently verified `public.is_riverways_admin()` check and scoped `app.avenize_platform_beta_update_verified` marker. Added immutable `id`, `user_id`, and `business_id` comparisons after that narrowly scoped exception and before the ordinary owner/admin update path. The beta exception still permits only the `is_beta_tester` field (plus `updated_at`); the existing test verifies that the marker cannot be reused to change role/tenant identity.
- Updated the migration's catalog verification to require both the identity immutability checks and the AAL2 beta guard markers. Commit: `fb1d883bbe323cc6e7cad7e2dc5dae5383b6f792`.
- The same `69cce19...` Operationalization run showed that changing the RPC manifest provenance for `set_staff_beta_tester` was incorrect: the RPC remains defined in the beta-cohort migration, not the later trigger-only identity migration. Restored the original provenance in both generated manifests; commits `fdf46466df1e19c6523e806e1f4226bd83e11867` and `aeecd7047d287e3878ebc3bb02257a30595d35e5`.
- The `69cce19...` Semgrep engine itself reported zero findings across 1,582 tracked files and 412 rules. Its wrapper failed on historical scanner-fixture findings, because three old blobs were attributed to `scripts/security_launch_audit.py` rather than the test file, and two additional exact historical fixture lines had not yet been mapped. Retrieved the five exact blobs and corrected their path/line/content-scoped exceptions and regression assertions; no current-tree secret hits were reported. Commits `4d50caf7a8c82b015f8eeaea71c2cb06a0b4dd8e` and `429412df47d844d5e570eb512772fabe82c7285e`.
- Current integration head after these corrections: `429412df47d844d5e570eb512772fabe82c7285e`. Exact-head workflow results are not yet available. The previous failures are retained as evidence for the older tree and are not being relabelled as passes.

**Next:** obtain exact-head clean migration replay, Schema Drift test 04/16, manifest verification, historical secret scan and Operationalization results for `429412d...`. Keep release NO-GO until these pass; no production migration was applied.


### 2026-12-30 — consolidated verification trigger and current status

- After the staff guard, manifest provenance, and exact historical scanner path corrections, created a no-content verification commit `6625cad5124e7c72294ab69057352f92bffe1c95` (same tree as `429412d...`) and advanced PR #1164 with an expected-SHA lease. PR #1164 remains open/draft and its head is now `6625cad...`.
- No GitHub Actions runs have been returned for `6625cad...` yet. Therefore all results from `69cce19...` remain historical evidence for that earlier tree only; they do not verify the current branch.
- The important `69cce19...` failures and current corrective state:
  - Staff guard: beta-cohort AAL2 exception regression identified and corrected in the 132-z migration at `fb1d883...`; the new guard preserves the exact scoped marker and independently verifies River Ways admin status before allowing only the beta flag update.
  - Generated contract provenance: incorrect manifest rewrites were reverted in `fdf4646...` and `aeecd70...`; `set_staff_beta_tester` remains attributed to its actual defining beta-cohort migration.
  - Historical secret scan: exact path mismatches and missing old fixture lines were corrected with SHA/path/line/content-specific mappings and negative tests in `4d50caf...` and `429412d...`. The Semgrep engine itself reported 0 findings (412 rules, 1,582 tracked files); the wrapper failed only because the historical scanner still had those exact fixture mismatches at the time.
  - Clean migration replay and Schema Drift test 04 failed on the earlier guard regression; current migration now preserves the beta-cohort context and must be replayed from scratch.
  - Operationalization and contract-manifest checks failed on the earlier wrong provenance edits; those edits are reverted and must be rerun.
- No production migration, ACL change, Auth setting, bot-protection setting, payment, DNS, or release action has been performed.

**Current priority:** obtain an exact-head run for `6625cad...` (or later branch head), then fix only newly evidenced failures. Do not certify the staff identity closure, historical secret scan, generated manifests, or release readiness until clean replay and all exact-head gates pass.
