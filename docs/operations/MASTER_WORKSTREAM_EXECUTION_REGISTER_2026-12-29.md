# Avenize Master Workstream Execution Register

**Register date:** 2026-12-29  
**Repository:** `River-Ways/fabric`  
**Integration baseline:** `integration/avenize-master-workstream-20261228` at `285baa304874f74de90a18d2432247dea0716846`  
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
- Master integration PR [#1164](https://github.com/River-Ways/fabric/pull/1164) is open/draft from `integration/avenize-master-workstream-20261228`, head `285baa304874f74de90a18d2432247dea0716846`.
- Payment/Ads candidate [#1200](https://github.com/River-Ways/fabric/pull/1200) is open/draft. Its head is a descendant candidate that must be reconciled with #1164; do not assume it is already included in #1164.
- The inspected #1164 exact-head check set contains both passing and failing checks, including security scanning, verification, migration and generated-contract checks. It is not merge/certification-ready.
- Prior inspection recorded Vercel Free/Hobby deployment quota exhaustion. Recheck current provider state before planning a Preview; do not infer current quota state from an older failure.
- Existing documents contain historical status snapshots. In particular, `MASTER_CLOSURE_CHECKLIST.md` and `LAUNCH_GATE.md` include dated evidence. Refresh their live claims before relying on them as current production truth.
- The Launch Gate explicitly records unresolved live payment certification, a live auth matrix, and staff role/tenant self-escalation as a production blocker in its documented baseline. These require current re-verification; do not assume the old date is today's live state.

## Master delivery register

| ID | Programme | Workstream | Continuity / existing evidence | Current stage | Priority | Next closure action | Closure evidence |
|---|---|---|---|---|---|---|---|
| A1 | Trust & release | Master integration | PR #1164; integration branch above | Active; exact-head checks include failures | P0 | Reconcile candidate descendants, classify every failing check, rerun on one exact SHA | Clean required CI; independent review; mergeability; release evidence |
| A2 | Trust & release | Ads Gate | Prior ADS-NETWORK-001 and CSP/consent evidence; Ads work is represented in current integration candidates | Implemented in part; not certified | P0 | Re-run gate against current source and current deployment; close live consent, withdrawal, attribution and reviewer evidence | Exact-SHA gate output plus independent browser/session and production evidence |
| A3 | Trust & release | Deployment / Vercel | Vercel integration work exists; previous Free/Hobby quota failure | Blocked / recheck external state | P0 | Check current deployment quota and Preview availability; deploy exact candidate SHA when permitted | Ready Preview URL, deployment SHA, smoke tests; no paid-plan upgrade |
| A4 | Trust & release | Authorization, RLS, tenant isolation | Security changes in #1164 and descendants; Launch Gate documents staff self-escalation as blocked at its baseline | Partially implemented; production certification open | P0 | Inspect current policies, grants, role mutation paths and protective migration; test adversarially | Cross-tenant read/write/RPC denial; role-escalation denial; exact production migration evidence |
| A5 | Trust & release | Database and migration integrity | Existing migration safety and schema checks; #1164 check set reports migration/contract failures | Active; not verified | P0 | Classify migration and generated-manifest failures; compare repo chain to production ledger before any apply | Clean local DB replay, generated contract diff, production migration inventory; no blind replay |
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
1. Inspect exact-head annotations and logs for PR #1164 failures.
2. Compare #1200 against #1164; determine whether it is a descendant, sibling or conflicting integration candidate before merging anything.
3. Classify each failed check as source defect, stale/generated artifact, external runner/provider failure or test-contract defect.
4. Fix confirmed source defects in isolated commits and rerun targeted tests.
5. Re-run full required checks on one exact integration SHA.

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

**Register owner:** Avenize master integration workstream.  
**Next update trigger:** Every material PR integration, exact-head check result, production verification or blocker change.
