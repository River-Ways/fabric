| A6 | Trust & release | Secret history scan | Launch Security run `52544612072` found no current-tree secret patterns; historical gate still flags detector/test fixture definitions in historical scanner revisions (10 listed matches). | Current tree clean; historical false-positive review pending; do not dismiss as pass | P1 | Inspect historical matched blobs and tighten fixture-scoped exclusions only for proven detector/test fixtures; retain real-secret regression controls | Historical scan passes with negative controls proving real keys still failnalization manifests | Run `52544611967` generated diff: 41 trigger additions (255→296); RPC source-definition updates; conservative `security_sensitive` escalations and `repairable` demotions across 28 tables + 3 functions. No `security_sensitive:true` downgrade was found in the patch; one apparent removal was only JSON key reordering. | Generated diff reviewed for downgrade direction; artifacts still stale/uncommitted | P1 | Finish semantic review of 28 conservative classification escalations and commit exact regenerated artifacts; rerun manifest gate | Generator tests pass; no security downgrade; regenerated artifacts match generator exactly |n, RLS, tenant isolation | `link_entities` NULL-role fix `f2f6b63`; Journey 8 regression `17a29cf`; CI wiring `cb58b66`; KPI NULL-role guard `8afc3f4`; subject-only regression `37347be`; Journey 8 fixture-context correction `fd61a81` | Source fixes implemented; fresh migration chain passed; migration apply test rerun pending | P0 | Confirm both subject-only and explicit role regression suites on `fd61a81`; review final function body and ACLs | Exact-head PostgreSQL replay and both regression suites pass; independent review of function body/ACLs; production migration inventory and controlled non-customer validation |nize Master Workstream Execution Register

**Register date:** 2026-12-29  
**Repository:** `River-Ways/fabric`  
**Integration baseline:** `integration/avenize-master-workstream-20261228` at `fd61a8193689b0f1e6540ee5b3977e3b1169cc0d` (2026-12-29 exact-head checkpoint)  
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
- Master integration PR [#1164](https://github.com/River-Ways/fabric/pull/1164) is open/draft from `integration/avenize-master-workstream-20261228`, current head `fd61a8193689b0f1e6540ee5b3977e3b1169cc0d`.
- Payment/Ads candidate [#1200](https://github.com/River-Ways/fabric/pull/1200) is open/draft. Its head is a descendant candidate that must be reconciled with #1164; do not assume it is already included in #1164.
- At `3718d611`, CI (`52538941054`), schema drift (`52538941076`), chain verification (`52538941092`) and ASAL-5 (`52538940998`) remained queued/pending; the chain's two jobs later started but logs were not yet downloadable. Follow-up commits `37347be` and `8afc3f4` added a subject-only JWT regression and a final-order NULL-safe guard for `refresh_business_metrics`. New exact-head workflow results for `8afc3f4` are not yet available. At `8afc3f4`, the fresh migration-chain verification passed both jobs, while CI's migration apply failed at Journey 8 due the test deactivating its owner fixture under a subject-only JWT; the staff-exit trigger then correctly rejected event emission after the owner lost active membership. Corrected the test to perform fixture deactivate/reactivate under empty trusted no-JWT claims and reapply subject-only claims only for the graph authorization probe (`fd61a819`). CI also confirmed 153 frontend test files / 1,419 tests passed. New exact-head runs for `fd61a81` are queued. This is runner allocation/queue blockage, not a test pass or failure. No exact-head pass is claimed.
- The prior exact-head combined status at `3718d611` reported Vercel – fabric failure linking to the Free/Hobby build-rate-limit page; the new `8afc3f4` status has not yet been independently polled to completion. Keep the plan free; no Pro upgrade. Combined Preview remains unavailable until the provider limit clears.
- Existing documents contain historical status snapshots. In particular, `MASTER_CLOSURE_CHECKLIST.md` and `LAUNCH_GATE.md` include dated evidence. Refresh their live claims before relying on them as current production truth.
- The Launch Gate explicitly records unresolved live payment certification, a live auth matrix, and staff role/tenant self-escalation as a production blocker in its documented baseline. These require current re-verification; do not assume the old date is today's live state.

## Master delivery register

| ID | Programme | Workstream | Continuity / existing evidence | Current stage | Priority | Next closure action | Closure evidence |
|---|---|---|---|---|---|---|---|
| A1 | Trust & release | Master integration || A1 | Trust & release | Master integration | PR #1164; exact head `fd61a8193689b0f1e6540ee5b3977e3b1169cc0d`; prior run 52544611995 showed 153 frontend test files / 1,419 tests passing, migration apply failed at Journey 8 fixture teardown; follow-up fixture-context correction committed | Active; new exact-head suite queued | P0 | Poll `fd61a81` runs; confirm migration apply and service-role RPC guard test; fix any new failure | Clean exact-head CI; independent review; mergeability; release evidence |n commits `37347be` and `8afc3f4` | Active; latest exact-head workflows not yet available | P0 | Poll the latest exact-head runs; diagnose confirmed failures; avoid redundant workflow triggers while queue is congested | Clean required CI; independent review; mergeability; release evidence |
| A2 | Trust & release | Ads Gate | Prior ADS-NETWORK-001 and CSP/consent evidence; Ads work is represented in current integration candidates | Implemented in part; not certified | P0 | Re-run gate against current source and current deployment; close live consent, withdrawal, attribution and reviewer evidence | Exact-SHA gate output plus independent browser/session and production evidence |
| A3 | Trust & release | Deployment / Vercel | Previous combined status at `3718d611` linked to Vercel Free/Hobby build-rate-limit page | Provider limit previously observed; current head not yet deployed | P0 | Retry Preview only after quota window clears; retain Free/Hobby; no alternate production lane or paid upgrade | Ready Preview URL, exact deployment SHA, artifact integrity and smoke tests |
| A4 | Trust & release | Authorization, RLS, tenant isolation | `link_entities` NULL-role fix `f2f6b63`; Journey 8 regression `17a29cf`; CI wiring `cb58b66`. Further review found the same SQL-NULL pattern in `refresh_business_metrics`; corrected with final-order migration `8afc3f49a6e59b70988ef42d00ab5301ef2ab452` and subject-only non-member regression in `37347be669ce2a9fa8b97c180410b4bed9a5e7bf`. | **Two NULL-role authorization paths corrected in source; exact-head verification pending** | P0 | Replay full migration chain including final-order KPI guard; run subject-only and role-bearing authorization assertions; inspect effective function definition and grants | Exact-head PostgreSQL replay; both regression suites pass; independent review of function body/ACLs; production migration inventory and controlled non-customer validation |
| A5 | Trust & release | Database and migration integrity | Contract generator now preserves prior sensitive classifications and fails closed on malformed prior manifests (`1ad25c6`, `12e92e7`, `e5ae015`, `f5fa4b9`, `3718d611`) | Implemented / unverified; Python regression suite queued in exact-head CI | P0 | Confirm Python security/manifest tests; regenerate artifacts only after tests; review every classification delta; reconcile repository chain to production ledger without replay | Clean exact-head tests, no silent security downgrade, clean local DB replay, production migration inventory; no blind replay |
| A6 | Trust & release | Secrets, dependencies, security scans | #1164 exact-head checks report CodeQL, Gitleaks, MobSF/Semgrep and launch-security failures | Blocked by failing checks | P0 | Fetch annotations/logs; fix confirmed source findings; rotate only if an actual exposed secret is confirmed and authorized | Clean scanners at exact SHA; no secrets in artifacts/logs |
| A7 | Trust & release | Backup, restore, incident recovery | Historical product-gap audit identifies restore/RPO/RTO and incident evidence needs | Needs fresh audit | P1 | Inventory actual backup policy and run a non-destructive restore drill in isolated environment | Restore evidence, measured RPO/RTO, runbook and owner |
| B1 | Commercial engine | Pricing catalogue and packaging | Commercial Constitution defines `pricing_tiers` as runtime authority and lists five codes (starter/team/business/pro/scale); PR #1026 is architecture/spec work, not runtime implementation | Architecture documented; runtime completeness unverified | P0 | Trace Pricing UI → authoritative DB catalog → server quote resolver → checkout; reconcile founding price locks and NGN/USD catalog | Tests proving displayed quote equals server-authoritative amount; no client-set amount; catalog/entitlement consistency |
| B2 | Commercial engine | Checkout and payment settlement | Existing Paystack/Paddle handlers; atomic settlement work in #1200; #1200 is draft | Implemented in part; not certified | P0 | Reconcile #1200 with #1164; finish exact-head tests and provider signature/idempotency/replay review | Provider sandbox evidence, ledger/subscription/entitlement invariants, failure/refund tests |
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


### 2026-12-29 15:51 UTC — Control Plane terminal result and exact-head queue recheck

- The older Control Plane run `52540955996` on SHA `1eb3fc1c1a75108a3549aab5681e3915308b5987` is now **completed / failure**; its only job `162558333831` is terminal. This resolves the prior uncertainty about whether it was still executing. It is not a pass or a certification.
- The uploaded report records `live_verification: NOT_CONFIGURED`; `production-certification` and `production-e2e` are **BLOCKED**. The log explicitly says live certification lacked the required `SUPABASE_KEY` and live E2E lacked dedicated/disposable account credentials. Therefore the old unsafe E2E journey did not proceed through its configured live-E2E gate. No production mutation is evidenced in this run's report; do not claim a successful production test or infer production state.
- The same report records `security-launch-audit` as **FAIL** (exit code 2). Other checks visible in the report include contract-manifest, schema-drift, RPC signatures and governance-schema passing. The security audit is the actionable failure to inspect and resolve; warnings about mass-assignment coverage, native auth throttling and mandatory bot protection remain release blockers rather than being treated as passes.
- Exact current PR #1206 head remains `d98b99d0d320e6dbc7db7b4605beb3e5a4d3f2b1`. CI run `52543611033` still has all 15 jobs queued at the 15:51 UTC recheck, including Migrations Apply Clean `162567487555`, Python Security and Manifest Tests `162567487603`, Schema Drift Check `162567487290`, and Unit Tests `162567487486`. No current-head CI result is yet claimed.
- PR #1206 remains open/draft/unmerged. No production migration, data/payment mutation, deployment, DNS change or paid-plan change was performed. Next: inspect the precise security-launch-audit finding from the uploaded Control Plane report, keep the exact-head CI under observation, and validate the disposable-account guard in a fresh safe test context before any future live E2E.


### 2026-12-29 — control-plane failure diagnosed and fail-closed key hydration fixed

- The previously long-running Control Plane workflow `52540955996` is now terminal: **failed**, not still running. Its job `162558333831` completed at 14:44 UTC. The uploaded report `18154637383` and job log show both live checks blocked because `SUPABASE_KEY` was missing; the E2E account credentials were also absent. The workflow hydrated the production Supabase URL and service-role key, but its public-environment hydration step wrote only `SUPABASE_URL` and discarded the publishable/anon key already detected in the production JavaScript bundle. The production E2E script correctly failed closed; no claim of a successful journey.
- Fixed in PR #1206 commit `bdccf97a2f909909ef2f95a10bbe0041422abec4`: `.github/workflows/avenize-control-plane.yml` now requires a supported public `sb_publishable_`/`sb_anon_` key in the deployed client bundle and writes it to `SUPABASE_KEY`, the variable consumed by the E2E/certification scripts. It explicitly does **not** substitute the service-role key. If no supported public key is present, the workflow exits non-zero instead of pretending the live gate is configured. Exact workflow source was re-fetched after commit and the intended block is present. Automated YAML/workflow execution and live validation are still pending.
- PR #1206 latest head is now `bdccf97a2f909909ef2f95a10bbe0041422abec4`. Previous queued checks belonged to `d98b99d0...` and must not be carried forward as results for this new head. Await fresh exact-head CI and Control Plane workflow results.
- The disposable-account safeguard remains in place: business creation, CRM/task/calendar writes, checkout initialization and cleanup are conditional on a newly provisioned `DISPOSABLE_USER`. A configured reusable E2E account remains read-only for business data and does not initialize a checkout.
- No live transaction was initiated by this code change; no production database, customer data, secrets, DNS, billing or production deployment was modified. PR #1206 and #1205 remain draft/unmerged. Release remains **NO-GO** pending exact-head checks, live session certification and independent validation.


### 2026-12-29 — ensure the repaired Control Plane gate actually runs on this candidate

- PR #1206 now contains two additional workflow fixes after `bdccf97a`: public Supabase key hydration (commit `bdccf97a2f909909ef2f95a10bbe0041422abec4`) and an explicit push-branch filter for `fix/link-entities-null-role-claim-guard-20261229` (commit `6a482a408fa0a1b07f12435dfa6eab39f861ec20`). The latter is necessary because the Control Plane workflow previously only ran on `main`, `develop` and `fix/continuous-operationalization-*`; this security branch was not eligible to trigger it. Workflow source was re-fetched and both changes are present.
- Latest #1206 head: `6a482a408fa0a1b07f12435dfa6eab39f861ec20`. No workflow run for this exact SHA was visible in the connected run query at the time of recording. Do not assume the trigger fired; re-poll and investigate workflow event/branch filters if no run appears.
- The old production Control Plane run `52540955996` is confirmed completed with failure. Its failure was a fail-closed configuration block: public `SUPABASE_KEY` absent, dedicated E2E credentials absent. It did not report a successful production journey and its job is no longer running. The script should continue to fail closed if the bundle key cannot be observed.
- Register update does not mark the fix verified. Required next evidence: exact-head workflow run; key hydration step successful without exposing key value; Control Plane report showing live checks no longer blocked solely by missing public key; then separately assess whether a dedicated E2E account or disposable provisioning path is configured and safe. No payment/checkout is to be initiated with a reusable account.


### 2026-12-29 — refreshed integration head and operationalization evidence

- PR #1206 remains open/draft/unmerged at exact head `6a482a408fa0a1b07f12435dfa6eab39f861ec20`. The Control Plane branch-trigger repair is now confirmed: push run `52545956331` was created for this exact SHA. Its single job `162575601071` is queued at the latest poll; no job step, public-key hydration result, or certification outcome is yet available. Keep the result **pending**, not passed.
- PR #1164 remains the integration spine and is now at `8afc3f49a6e59b70988ef42d00ab5301ef2ab452`. Its latest pull-request workflow set includes two completed successes (Standalone Feature Completeness and Brand Constitution), one completed cancellation (Mobile Native Build), and multiple queued/pending checks. The Operationalization workflow `52544611967` completed **failure** on this exact SHA.
- Operationalization failure diagnosis: typecheck, lint, build, and unit tests all passed; unit tests report **153 files / 1,419 tests passed**. The final repository-cleanliness guard failed because regeneration changed three committed governance artifacts: `supabase/constitution/rpc-manifest.json`, `supabase/constitution/trigger-manifest.json`, and `supabase/contract/production_contract.json` (376 insertions / 171 deletions). The workflow uploaded patch artifact `18156700457` (`avenize-operationalization-generated.patch`). This is generated drift, not a TypeScript/build/unit-test failure. Do not disable the cleanliness guard or accept generated files blindly.
- Initial review of the generated patch shows meaningful governance changes that require source-level validation before adoption: trigger manifest count changes from 255 to 296; RPC provenance moves to newly added late-numbered migrations; and security-sensitive classification changes for `get_plan_features`, `resolve_plan_tier`, and `transition_operational_intelligence_case`. The patch also adds triggers across attendance, automation, business subscriptions, and other modules. Validate each newly discovered trigger against actual migration definitions and verify the RPC security classification against function body, SECURITY DEFINER status, grants, and search_path before committing these artifacts. In particular, inspect why the late-numbered migrations sort after the existing migrations and whether the generator's `defined_in` provenance is accurate.
- The generated patch has been preserved and inspected as evidence only; no generated artifact has been committed. No test guard was weakened. The #1164 integration journey authorization failure and Python security/manifest failure previously recorded remain separate blockers unless a newer exact-head run supersedes them.
- Current order: (1) monitor Control Plane run `52545956331` on #1206; (2) validate generated governance-manifest deltas and correct the underlying generator/source if necessary, then regenerate deterministically; (3) resolve #1164's migration fixture authorization and classifier failures on its current SHA; (4) refresh all exact-head checks before any integration/release decision. Ads Gate/release remains **NO-GO**. No production data/payment mutation, live transaction, DNS, billing, or production release action was taken.


### 2026-12-29 15:08 UTC — exact-head CI progress and Control Plane status semantics fix

- PR #1206 advanced through source commits to current head `dc073cf4424a68c3f4642c9cd1a13533164eed47`; remains OPEN, DRAFT, UNMERGED.
- CI run `52543611033` on the earlier `d98b99d` tree completed 15/15 core jobs successfully (Schema Drift, Unit Tests, Edge Functions Type Check, Anti-Slop, Migrations Apply Clean, Session Lifecycle Contract, Agent Harness, Lint, Python Security/Manifest, Localization, UX, UI Contract, UI/UX, Design, Type Check). Its separate Build job `162578367976` was queued at the last poll. These are earlier-head results and must not be presented as validation of later commits.
- The previous Control Plane artifact `18154637383` was downloaded and parsed. It shows the static security launch audit exits 2 because several controls are intentionally unresolved/WARN (effective RLS inventory, route-level server authorization, tenant isolation, mass-assignment coverage, native auth throttling, bot protection, and complete input validation). This is not equivalent to a confirmed exploit finding, but remains a genuine release blocker. The report also shows live production certification and production E2E BLOCKED because required public key / dedicated E2E credentials were unavailable.
- Found a correctness bug in `scripts/avenize_control_plane.py`: the wrapper classified every non-zero exit as FAIL, although `scripts/security_launch_audit.py` deliberately uses exit 2 for unresolved controls. This caused the report to mislabel a BLOCKED security audit as FAIL.
- Corrected wrapper mapping in commit `5e46284b6c28ba00fa2e72b0f1c4ad686c19b3ae`: exit 0 → PASS, exit 2 → BLOCKED, other required non-zero → FAIL, optional non-zero → WARN. Added regression tests in `tests/security/test_control_plane_status.py` in commit `dc073cf4424a68c3f4642c9cd1a13533164eed47`, covering PASS/BLOCKED/FAIL/WARN mapping. This improves truthful reporting without relaxing any security control.
- Exact-head PR checks for `dc073cf` now show a fresh Control Plane run `52547879166` queued. It must execute the new tests and wrapper change before the fix is considered verified. Cloudflare Workers Builds checks still fail; they are not Vercel evidence and do not change the selected Vercel deployment preference.
- Next: poll exact-head CI and Control Plane; inspect the build result; if the new regression tests fail, fix them. Then prioritize real security closure: effective RLS/grant inventory, route-level authorization/mass-assignment matrix, auth abuse throttling and bot protection, followed by safe dedicated/disposable live E2E. Keep PR draft/unmerged until current-head checks and independent review pass.
- No production DB, customer data, payment, checkout, DNS, deployment, or paid-plan changes were performed.


### 2026-12-29 — production-mutating checks now require explicit dispatch opt-in

- Review of the exact #1206 Control Plane source exposed a safety gap: when production Supabase credentials were hydrated, `scripts/avenize_control_plane.py` could automatically invoke two mutating production checks on every push/scheduled run. The E2E path provisions a disposable auth user/business, writes CRM/task/calendar records, and initializes a checkout. The certification path may provision a temporary identity and grant it River Ways platform-admin access for governance probes. These are production mutations and must not run as automatic CI side effects.
- Fixed on PR #1206:
  - Workflow commit `918d662bd755d1d831e4637ee6c130c9836536aa` added `run_production_e2e` workflow-dispatch input, default false, and passed an explicit opt-in environment flag.
  - Control Plane script commit `9294e707c0b8a9cf8c39d6380122c9daa94bceb1` blocks E2E unless the opt-in flag is true.
  - Workflow commit `9c7ff8e35ae1439f1b8ea111ce58766f4f31ab9b` added separate `run_production_certification` input, default false, and passed its opt-in environment flag.
  - Script commit `0f10dadbe14b24a160dcc576a7d58f061aa529dc` blocks production certification unless that flag is true.
- Both live mutation paths now require an explicit manual `workflow_dispatch` with the corresponding boolean enabled. Push and scheduled runs default to non-mutating behavior; the live checks are reported **BLOCKED** (not passed) until deliberately authorized. No manual dispatch with either opt-in was performed.
- Exact current PR #1206 head: `0f10dadbe14b24a160dcc576a7d58f061aa529dc`. Push-triggered Control Plane run `52548184960` was created for this exact SHA and is queued (job `162583273769`). The earlier queued run `52545956331` was cancelled by the workflow's concurrency policy after newer commits; it did not complete a test. Await the new run's steps/report to verify the opt-in gates at runtime.
- PR #1206 remains draft/unmerged. No production user/business/CRM/task/calendar record, checkout, payment, customer data, DNS, billing or release action was initiated by this change. The prior integration Operationalization run on #1164 SHA `8afc3f49a6e59b70988ef42d00ab5301ef2ab452` remains failed only at the final generated-artifact cleanliness guard after typecheck, lint, build and 1,419 unit tests passed; generated governance artifacts remain uncommitted pending source-level review. Release remains **NO-GO**.


### 2026-12-29 — generated manifest source review refinement

- Reviewed the contract generator's classification logic and representative migration definitions behind the operationalization patch. The new `get_plan_features` classification is supported by an explicit `REVOKE EXECUTE ... FROM anon`; `resolve_plan_tier` has an explicit authenticated EXECUTE grant; and `transition_operational_intelligence_case` has explicit PUBLIC/anon revocation plus authenticated EXECUTE grants. The generator deliberately treats exact function privilege statements as security-sensitive, so these three classification changes are supported by source-level privilege evidence rather than name-only heuristics.
- Confirmed representative newly listed lifecycle triggers are explicit `CREATE TRIGGER` definitions in their named migrations, including the business lifecycle automation triggers. This supports the direction of the generated trigger-manifest expansion, but does not yet certify every one of the 41 added trigger entries or the entire generated contract diff.
- Do not discard the generated patch or weaken the operationalization cleanliness guard. Remaining work is a complete migration-to-manifest reconciliation and deterministic regeneration on the selected integration candidate, followed by exact-head CI.
- PR #1206 remains at `0f10dadbe14b24a160dcc576a7d58f061aa529dc`; Control Plane push run `52548184960` / job `162583273769` remains queued. The production-certification and production-E2E paths are now separate explicit manual-dispatch opt-ins, default false. No manual opt-in was exercised.

### 2026-12-29 — latest candidate rechecked after workflow safety changes

- PR #1206 remains OPEN, DRAFT and UNMERGED at head `0f10dadbe14b24a160dcc576a7d58f061aa529dc`; base remains `integration/avenize-master-workstream-20261228`. The PR head has advanced beyond the previously reported `dc073cf`; prior-head test results do not certify this SHA.
- The earlier Control Plane run `52547879166` for `dc073cf` is **completed / cancelled** (job `162582227997`). It is not a pass or failure and provides no evidence that the new status-mapping regression tests executed.
- A fresh push-triggered Control Plane run `52548184960` exists for exact head `0f10dad`; job `162583273769` is **queued**. Its job-step list is empty at this poll. No exact-head test, static gate, or runtime opt-in behavior is yet verified.
- Source review of the PR patch confirms two independent manual opt-ins, both default false: production certification may provision a temporary identity and grant River Ways platform-admin allowlist access; production E2E may create a disposable user/business, write CRM/task/calendar records and initialize checkout. Automatic push/scheduled runs therefore leave these production-mutating checks blocked. No manual dispatch opt-in was invoked.
- Source review confirms the Control Plane maps child exit code 0 → PASS, 2 → BLOCKED, other required non-zero → FAIL, and optional non-zero → WARN; the report verdict is FAIL if any FAIL exists, otherwise BLOCKED if any BLOCKED exists, otherwise PASS. The four regression tests are present in the PR patch but remain unexecuted on the current head.
- Current priority: wait for the queued exact-head Control Plane run; inspect its logs/report and the regression test result. Separately obtain full CI/migration replay for the current PR head (no pull-request event run is currently returned for this SHA). Do not use older-head 15/15 CI as current evidence. Then continue the P0 security audit remediation (effective RLS/grants, route authorization/mass assignment, native auth throttling, mandatory bot protection and strict server-side input validation).
- PR remains unmerged. No production certification, production E2E, payment/checkout, customer-data mutation, DNS, paid-plan change or production release was performed. Release remains **NO-GO**.


### 2026-12-29 — exact-head refresh and generated governance artifact reconciliation

- Refreshed PR #1206: remains open/draft at `0f10dadbe14b24a160dcc576a7d58f061aa529dc`. Control Plane run `52548184960` / job `162583273769` is still queued; no step-level execution evidence is available. Do not count it as a pass.
- Refreshed PR #1164 integration spine: advanced to `fd61a8193689b0f1e6540ee5b3977e3b1169cc0d`. Exact-head pull-request workflows were created; at this poll they were queued. The CI, Schema Drift, Operationalization, Free Security, Launch Security and related jobs have not yet supplied results on this SHA.
- Retrieved and inspected the exact generated-artifact patch from Operationalization run `52544611967` (artifact `18156700457`). It modifies only:
  - `supabase/constitution/rpc-manifest.json` (32 lines changed),
  - `supabase/constitution/trigger-manifest.json` (209 lines changed; count rises 255 → 296),
  - `supabase/contract/production_contract.json` (306 lines changed).
- Source-level explanation for the 41-trigger increase is confirmed: the previous trigger regex did not recognise PostgreSQL `INSTEAD OF` triggers or `UPDATE OF column-list` events. The current generator's expanded event grammar handles both. Representative previously omitted source definitions include `approval_requests_update` (INSTEAD OF UPDATE) and `trg_contacts_sync_name` (BEFORE INSERT OR UPDATE OF name, full_name). The patch adds 41 distinct trigger records; retain them pending deterministic exact-head rerun rather than discarding the parser fix.
- The generated production contract strengthens 30 existing object classifications from repairable/non-sensitive to security-sensitive/non-repairable (27 tables and 3 functions). The table changes align with explicit sensitive domains such as account balances, bank/payment/entitlement ledgers, staff, invites, retention and role-related records. The three RPC changes (`get_plan_features`, `resolve_plan_tier`, `transition_operational_intelligence_case`) are supported by exact function EXECUTE grant/revoke statements in canonical migrations. The generator preserves previously protected classifications, preventing silent downgrades.
- RPC provenance changes point to newer lexicographically later `zz...` migrations that redefine/guard the functions; this matches the generator's documented “later migration wins” model. It still needs migration-chain/runtime reconciliation because legacy non-timestamp migration naming and actual Supabase application order are a separate risk; do not assume source filename order proves production application.
- The generated patch has been retained as CI evidence and reviewed; no manifest files have been committed and no cleanliness guard has been disabled. The remaining step is to integrate the generated outputs on the selected candidate and rerun exact-head deterministic checks. Do not claim manifest certification from source review alone.
- Current release status remains **NO-GO**. No production database changes, customer data changes, payments, production certification opt-in, E2E opt-in, DNS, billing or release actions were performed.
