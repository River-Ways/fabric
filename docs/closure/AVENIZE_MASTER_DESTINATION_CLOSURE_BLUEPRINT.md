# Avenize Master Destination & Closure Blueprint (AMDCB-001)

**Version:** 0.1 — baseline and first-pass reconciliation  
**Assessment date:** 2026-12-27  
**Repository:** `River-Ways/fabric`  
**Baseline main:** `ee853666ec98fde08273db0f83dad35f6829b227` (2026-11-26)  
**Working branch:** `docs/master-destination-closure-blueprint-20261227`  
**Authority:** Destination requirements govern. Repository implementation, CI, Preview, production observations and human confirmation are separate evidence classes.

> Completion is measured by the proportion of the intended business that can be demonstrated to exist and operate—not by commits, tickets closed, files changed or features claimed.

---

## 1. Governing objective

Deliver the required Avenize business outcome with the fewest necessary changes, shortest safe elapsed time, lowest avoidable cost and strongest independently verifiable evidence.

Avenize is intended to be a globally usable, owner-led small-business operating system. A business owner should be able to discover Avenize, understand its value, independently establish a workspace, invite a team, operate core business workflows, understand business performance and know what to do next—without requiring a technical implementer.

Public positioning: **Your business, in clear view.**

### Operating constraints

- Vercel is the intended authoritative deployment platform for the next release path. Keep Vercel Free/Hobby; no paid upgrade without explicit approval.
- Existing Cloudflare production traffic remains protected until the Vercel candidate is independently verified and production cutover is separately approved.
- No production DNS change, production promotion, production migration, customer-data mutation, live payment or secret disclosure is authorised by this reconciliation document.
- Never treat implementation as verification, verification as integration, integration as release, or release as certification.
- A blocked or cancelled test is not a pass. A historical pass does not prove the current head.

## 2. Destination pictures

### A — Customer experience

**Finished picture:** A real owner can discover Avenize, understand value and pricing, register, verify email, recover access, create a business, configure the workspace, invite employees, activate useful capabilities, complete a first meaningful business action and obtain support.

**Acceptance:** A controlled, independently observed end-to-end journey succeeds from public discovery through first value, including recovery and invitation branches. No dead ends, false success messages or wrong-business routing.

### B — Complete product

**Finished picture:** Advertised capabilities work as connected business workflows. Modules share authoritative data, enforce entitlements and role boundaries, expose useful empty/loading/error/recovery states and preserve auditability.

**Acceptance:** Every launch-promised capability has a named owner journey, backend/data contract, authorization test, failure-state test and integrated journey test. No material capability is certified from UI presence alone.

### C — Owner control centre

**Finished picture:** The owner can understand the business's operational and financial position, customers, sales, people, work, risks, opportunities and next actions from trustworthy information.

**Acceptance:** Key dashboard and intelligence measures reconcile to their source records, show freshness and coverage, distinguish unknown from zero, and do not imply causation or completeness unsupported by evidence.

### D — Platform and engineering foundation

**Finished picture:** Builds and deployments are reproducible; identity, tenant isolation, data integrity, payments, monitoring, backup/recovery, performance, security, secrets and rollback are controlled.

**Acceptance:** The same exact release SHA passes required code, database, security, UX, performance, deployment and integration gates; the deployed artifact is identifiable; rollback and incident procedures are executable.

### E — Trust, compliance and legal readiness

**Finished picture:** Avenize handles personal and business data responsibly, communicates truthfully, operates consent and privacy rights, manages vendors and incidents, and contracts under the correct legal identity and applicable jurisdictions.

**Acceptance:** Each applicable obligation has an owner, implemented process, evidence of operation, retention/access boundary and legal review where interpretation is required. No unsupported certification or compliance claims.

### F — Commercial and growth readiness

**Finished picture:** Customers can discover, evaluate, buy, onboard, receive value, renew or cancel, get support and be measured through accurate attribution.

**Acceptance:** A controlled, evidence-backed path exists from acquisition to first value and genuine payment lifecycle; revenue and attribution reconcile to source records and exclude test activity.

### G — Operating organisation

**Finished picture:** Customer ownership, support, escalation, finance, vendor management, access, internal reporting, continuity and decision-making function without the founder manually coordinating every routine event.

**Acceptance:** Every critical operating process has a named accountable role, trigger, SLA, escalation, evidence record and tested fallback.

---

## 3. Requirement register — first-pass baseline

Status vocabulary:

- **PASS:** requirement met with current, applicable evidence.
- **PARTIAL:** some elements implemented; acceptance not complete.
- **UNVERIFIED:** implementation or historic claim exists, but current evidence is insufficient.
- **FAIL:** a relevant test or observation demonstrates the requirement is not met.
- **MISSING:** required capability or control is absent.
- **NOT APPLICABLE:** documented rationale demonstrates the requirement does not apply.

Evidence classes must be stated: **SOURCE**, **AUTOMATED TEST**, **CI EXACT-SHA**, **PREVIEW**, **PRODUCTION**, **HUMAN / CUSTOMER**, **LEGAL REVIEW**.

| ID | Destination | Requirement / acceptance condition | Streams | Initial state | Evidence / gap |
|---|---|---|---|---|---|
| A-01 | A | Registration, email verification and first-owner setup complete without implementer | 07, 08 | UNVERIFIED | Historical feature matrix is dated 2026-08-29; current live journey needs fresh proof. |
| A-02 | A | Password reset request, delivered link, valid token, password change and subsequent login work | 08, 10 | FAIL — reported | Founder reported reset link failure on 2026-12-26. Reproduce and diagnose against current runtime. |
| A-03 | A | Invited employee completes email confirmation and joins the inviting business | 08, 09, 10 | PARTIAL | PR #1139 source fix; exact-head CI, security and database journey checks fail. Production remains unverified. |
| A-04 | A | Seat limits are enforced at invitation redemption, including concurrent attempts | 06, 08, 09 | PARTIAL | Included in PR #1139; exact-head verification fails. |
| A-05 | A | Customer support intake reaches a monitored owner and produces accountable follow-up | 09, 10 | UNVERIFIED | Historic compliance ledger says support intake was not connected; recheck current source and live route. |
| B-01 | B | Each advertised module has a complete owner journey and valid empty/error/recovery states | 07 | PARTIAL | Feature-readiness matrix is old and contains historic OK claims; not a current certification. |
| B-02 | B | Cross-module records and events remain consistent through customer-to-revenue workflows | 05, 06, 07, 09 | UNVERIFIED | Contract and database tests exist; integrated customer fixture journey remains to be proven. |
| B-03 | B | Role, entitlement and business membership boundaries hold at UI, RPC and RLS layers | 04, 05, 07, 09 | PARTIAL | PR #1137 only fixes frontend fail-closed tool visibility; it explicitly does not certify RLS/RPC or production authorization. |
| C-01 | C | Dashboard metrics reconcile to authoritative business records and expose coverage/freshness | 05, 07 | PARTIAL | Customer-first PR #1120 strengthens metric integrity; end-to-end rendered and customer validation remains. |
| C-02 | C | Unknown, zero, test data and real customer data are never conflated | 05, 07, 11 | PARTIAL | Honest-measurement work exists; verify all producers, dashboards and reports. |
| D-01 | D | One authoritative Vercel deployment path is reconciled with the selected candidate | 01, 02 | FAIL / CONFLICT | Main `vercel.json` explicitly disables Vercel and calls Cloudflare production. PR #1048/#1127 are divergent from Ads Gate candidate; no production cutover. |
| D-02 | D | Exact candidate SHA passes all mandatory CI/security/schema/UX/performance gates | 02, 04, 05 | FAIL | Ads Gate PR #1114 head `3f7768c...`: ASAL-5, Launch Security, Adversarial Battery, Mobile Native Build and Acquisition Readiness failed; remaining named gates passed. |
| D-03 | D | Candidate Preview is deployed and independently browser-validated | 01, 02 | UNVERIFIED / BLOCKED | PR #1114 reports Free-plan Preview deployment cap for newer exact head; previous READY Preview was another SHA. |
| D-04 | D | Production schema equals the approved migration/contract baseline | 02, 05 | UNVERIFIED | Main migration matrix is stale (last probe 2026-08-15); current production migration state not proven here. |
| D-05 | D | Backups, restoration, monitoring, incident response and rollback are executable | 01, 02, 04 | UNVERIFIED | Runbooks and controls exist in source; current rehearsal and production evidence needed. |
| E-01 | E | Consent blocks non-essential measurement before consent and on withdrawal | 03, 04, 10 | PARTIAL | Consent tests and implementation exist; exact candidate has failed security/acquisition checks and live verification remains. |
| E-02 | E | Privacy rights, retention, deletion and legal holds operate safely end-to-end | 04, 05, 12 | PARTIAL | Multiple privacy migrations/PRs exist; processor authorization and destructive completion evidence remain open. |
| E-03 | E | Public privacy/security claims are substantiated by actual controls and independent evidence | 04, 12 | UNVERIFIED | International readiness ledger explicitly warns against unsupported claims; current public wording needs audit. |
| E-04 | E | Correct legal identity, contracts, terms, privacy contact and jurisdictional duties are documented | 12 | PARTIAL | Legal work is ongoing; Avenize must not be represented as a separate incorporated company until verified. |
| F-01 | F | Pricing and checkout use server-authoritative prices and accurate entitlements | 06, 07 | PARTIAL | Payment foundations and tests exist; production lifecycle evidence remains separate. |
| F-02 | F | Genuine provider transaction, webhook, ledger, refund, entitlement and reconciliation lifecycle succeeds | 06 | UNVERIFIED | Candidate has payment/refund tests; genuine controlled provider transaction and production reconciliation are not certified. |
| F-03 | F | Acquisition path, campaign attribution and customer conversion are measured honestly | 03, 11 | PARTIAL | Growth tooling and consent work exist; PR #1114 Acquisition Readiness failed. |
| F-04 | F | Public discovery, SEO/AEO and conversion paths reach working signup/contact channels | 10, 11 | PARTIAL | Discovery and growth PRs exist; actual leads, monitored contact and customer conversion evidence required. |
| G-01 | G | Support tickets have accountable ownership, SLAs, escalation and customer updates | 09, 10 | PARTIAL | Customer operations and SLA work exist; live operational exercise and reporting needed. |
| G-02 | G | Finance, vendor, access and internal continuity processes have owners and evidence | 01, 09, 12 | UNVERIFIED | Operating documentation exists; execution evidence and role coverage need confirmation. |

This is an initial requirement inventory, not the final exhaustive acceptance catalogue. Expand it only where the destination or a real gap requires it.

---

## 4. Current repository and release evidence snapshot

### 4.1 Repository baseline

- Default branch: `main`.
- Current observed `main` SHA: `ee853666ec98fde08273db0f83dad35f6829b227`, committed 2026-11-26.
- Repository last pushed: 2026-12-26.
- This mismatch means the current working state is distributed across branches and open PRs. Main alone is not a current picture of all work.

### 4.2 Selected Ads Gate candidate

PR #1114, draft, branch `ads-gate/final-certification-r4-20261226`, current observed head `3f7768c40bf1daeaf2575f3b3e7bfd2913f3672d`.

Exact-head workflow snapshot retrieved 2026-12-27:

**Success:** Launch Performance, Agent Harness, Standalone Feature Completeness, Store Readiness, Brand Constitution, Dependency Review, Capability Foundation, Schema Drift Check, Operationalization, Chain Verification, CodeQL, Free Security Certification, UX Tests, CI.

**Failure:** Mobile Native Build, ASAL-5 Security Gate, Launch Security, Free Adversarial Security Battery, Acquisition Readiness Evidence.

PR body has historical intermediate-SHA narratives. The list above is the current exact-head run snapshot; do not substitute earlier SHA results. Candidate remains draft / NO-GO.

### 4.3 Vercel integration

- PR #1048 is a non-draft Vercel production-target PR, but its head `c51ce00...` has failed Chain Verification, Free Security Certification, Schema Drift, Adversarial Security, Operationalization, Launch Security, Acquisition Readiness, Launch Performance, ASAL-5 and CI. It is not an acceptable merge target.
- PR #1127 is a draft integration PR with a dirty/divergent merge state. Its own analysis records 118 commits unique to the Vercel branch, 267 unique to the Ads Gate branch and 31 overlapping files. It explicitly says not to merge wholesale.
- PR #1114 reports the exact-head Preview blocked by the Vercel Free-plan deployment cap; an earlier Preview on another SHA being READY does not satisfy exact-head Preview acceptance.
- No DNS cutover, production promotion or Cloudflare shutdown is authorised.

### 4.4 Other high-impact work

- PR #1139: employee invitation and seat enforcement; exact-head CI/security/database workflows failed.
- PR #1137: frontend tool-access fail-closed correction; exact-head CI/security workflows failed and it is not a database authorization certification.
- PR #1115: global compliance roadmap and control register; documentation foundation only, not implementation or legal certification.
- PR #1120: customer-first operating doctrine and customer success controls; exact-head status and rendered operational proof must be checked before acceptance.
- PR #1106: migration rehearsal evidence explicitly says disposable DB execution was blocked because PostgreSQL tooling/socket were unavailable; no chain replay or migration certification was performed.
- PR #1108: CSP fix has a source/build test claim; it is Cloudflare-specific and must be reconciled with Vercel host policy rather than treated as Vercel proof.

### 4.5 Stale records requiring supersession, not blind reuse

- `AVENIZE_FEATURE_READINESS_MATRIX.md` generated 2026-08-29.
- `GLOBAL_PRODUCT_GROWTH_READINESS.md` dated 2026-09-26.
- `supabase/reconciliation/PRODUCTION_MIGRATION_MATRIX.md` references a live probe from 2026-08-15.
- `docs/compliance/INTERNATIONAL-READINESS.md` assessment dated 2026-10-10.
- `LAUNCH_GATE.md`, `MASTER_CLOSURE_CHECKLIST.md`, and older closeout documents contain historic assumptions and must be revalidated against current decisions and exact release candidates.

Historic records remain useful leads, not current PASS evidence.

---

## 5. Twelve-stream ownership map

| Stream | Scope | Destination pictures |
|---|---|---|
| 01 Infrastructure and deployment | Hosting, domains, build/deploy, environments, backup/restore | D, G |
| 02 CI/CD and engineering reliability | Exact-SHA gates, test reliability, reproducibility, release evidence | D |
| 03 Ads Gate | Consent, measurement, pixel/analytics governance, acquisition gate | E, F |
| 04 Security and compliance | Threats, RLS, authorization, privacy/security controls, incidents | D, E |
| 05 Database and data integrity | Migrations, schema contracts, tenant boundaries, lineage, reporting truth | B, C, D, E |
| 06 Payments and billing | Pricing, checkout, provider rails, ledger, refunds, entitlements | B, C, F |
| 07 Product and module completeness | Business workflows, module integration, owner experience | A, B, C |
| 08 Authentication and onboarding | Signup, verification, reset, invitations, workspace setup | A, D |
| 09 Customer and team operations | Customer success, roles, HR/team workflows, operational ownership | A, B, G |
| 10 Support and communications | Email, notifications, support intake, response and escalation | A, E, G |
| 11 Growth and distribution | SEO/AEO, referrals, campaigns, acquisition, attribution | A, F |
| 12 Legal and commercial readiness | Legal identity, contracts, policies, pricing/commercial obligations | E, F, G |

A requirement has one canonical ID even when it touches several streams. The primary stream owns closure; other streams are supporting dependencies.

---

## 6. Critical path and execution sequence

### Wave 0 — Baseline and branch reconciliation

1. Confirm selected candidate and exact SHA.
2. Build a PR/branch dependency graph; identify superseded branches, duplicate fixes and divergent integrations.
3. Compare the candidate against main and inspect the minimal Vercel deployment surface.
4. Reconcile existing docs and evidence into this register; do not create duplicate tickets for existing work.
5. Establish a single closure ledger and current owner for each blocking requirement.

**Exit:** one selected candidate lineage, no ambiguous source of truth, and every blocking requirement linked to evidence and an action.

### Wave 1 — Customer access and first value

1. Reproduce password reset failure on the actual current runtime.
2. Trace reset request → email provider → link → callback → token validation → password update → login.
3. Reconcile invite PR lineage and run the full owner/invitee multi-user journey.
4. Validate seat limit, expiry, replay and wrong-business denial.
5. Verify real support intake and customer follow-up.

**Exit:** owner and employee journeys pass with controlled accounts and evidence.

### Wave 2 — Shared platform blockers

1. Reconcile Vercel config and candidate lineage without merging divergent branches wholesale.
2. Resolve exact-head security, ASAL-5 and adversarial battery failures.
3. Re-run schema and migration checks on a provisioned disposable database.
4. Reconcile production migration ledger and contract only through approved read-only probes first.
5. Complete Preview validation on the exact candidate SHA when quota permits; do not upgrade plan to bypass cap.

**Exit:** exact candidate passes all required technical gates and Preview checks.

### Wave 3 — Product and business truth

1. Select launch-critical owner journeys from the advertised product scope.
2. Verify cross-module records, permissions and event lineage.
3. Reconcile dashboards and intelligence to authoritative records.
4. Verify empty/error/recovery states and role visibility.
5. Confirm global launch-critical basics: currencies, timezone, localization, data privacy and market-appropriate configuration.

**Exit:** every launch-promised workflow is integrated and the owner control centre is demonstrably accurate.

### Wave 4 — Commercial, trust and operating proof

1. Run an authorised controlled payment lifecycle with test credentials and explicit test markers.
2. Verify settlement, duplicate webhook, failure, refund, entitlement and revenue attribution.
3. Complete consent and withdrawal network tests.
4. Close legal identity, customer terms, privacy notices and applicable legal reviews.
5. Exercise customer support, escalation, retention and operational continuity.

**Exit:** acquisition-to-value-to-payment and customer-support journeys have evidence; legal and operating requirements have accountable owners and records.

### Wave 5 — Certification and separately approved release

1. Freeze exact candidate SHA.
2. Run full required CI and independent review.
3. Confirm Preview artifact and production configuration.
4. Assemble evidence pack and unresolved-risk statement.
5. Issue release recommendation.
6. Obtain separate explicit approval for any production promotion, DNS change or production migration.
7. After release, verify live customer journeys and monitor rollback triggers.

**Exit:** only the requirements explicitly designated launch-essential must be PASS for the relevant release decision. Post-launch and ongoing obligations remain visible and owned.

---

## 7. Mouse → Maize → Cheese execution contract

Every work item must state:

1. **CHEESE:** the customer/business outcome and requirement IDs it closes.
2. **MOUSE:** observed failure, root cause and evidence.
3. **SHORTEST PATH:** minimum effective fix, dependencies and what will not be changed.
4. **MAIZE:** implementation with regression coverage and diagnostics.
5. **PROVE:** targeted tests plus independent verification.
6. **INTEGRATE:** full journey and cross-system validation.
7. **CERTIFY:** exact SHA/environment, evidence, remaining risk and final status.
8. **LEARN:** durable regression protection and reusable diagnostic.

No item is active without a measurable contribution to destination closure. Non-blocking improvements go to a separate backlog.

### Work-state vocabulary

`NOT STARTED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → RELEASED → CERTIFIED`

Do not skip states. Record environment and SHA for every verification result.

---

## 8. Release decision rules

- **GO for Preview validation:** candidate has the required build and isolated test configuration; no production traffic or data changes.
- **GO for controlled beta:** every explicitly designated beta-essential requirement passes, live security and tenant isolation are proven, rollback is ready, and customer support is staffed.
- **GO for paid acquisition:** commercial payment, consent, attribution, support, legal and production monitoring requirements all pass.
- **Production cutover:** separate approval after candidate certification; preserve Cloudflare fallback until Vercel live behavior is independently verified.
- **NO-GO:** any critical requirement is FAIL, BLOCKED or UNVERIFIED; any exact-head mandatory gate fails; any unresolved tenant/data/payment/security risk remains.

## 9. Evidence ledger format

Every evidence record must include:

| Field | Required content |
|---|---|
| Requirement ID | Stable identifier |
| Evidence type | Source / test / CI / Preview / Production / Human / Legal |
| Repository SHA | Exact commit, where applicable |
| Environment | Local / disposable DB / staging / Preview / production |
| Observation | What was actually tested or seen |
| Result | PASS / FAIL / BLOCKED / NOT RUN |
| Timestamp | UTC timestamp |
| Artifact | Workflow run, test report, sanitized log, screenshot, signed review or operational record |
| Limitations | What the evidence does not prove |
| Reviewer | Independent reviewer where required |

Secrets, personal customer data and raw sensitive scanner output must not be copied into this register.

---

## 10. Immediate next actions

| Order | Action | Why first | Completion evidence |
|---|---|---|---|
| 1 | Reproduce and diagnose the password-reset failure | Direct customer blocker, likely shared auth/email path | Reproduction, root cause, fix, full reset journey |
| 2 | Reconcile PR #1114 current head and its five failed gates | Determines whether candidate can proceed | Failure-specific logs and exact-SHA rerun |
| 3 | Reconcile Vercel PR #1048/#1127 with Ads Gate candidate | Deployment source-of-truth conflict | Minimal reviewed Vercel patch on selected candidate |
| 4 | Reconcile invitation PR #1139 with related invite branches | Avoid duplicate fixes and preserve complete journey | One chosen implementation with passing DB and browser journey |
| 5 | Re-run migration rehearsal with available PostgreSQL environment | No current chain replay proof | Disposable full-chain apply/replay and security invariants |
| 6 | Revalidate production schema and payment lifecycle using authorised read-only/controlled procedures | Current live matrices are stale | Fresh production contract and controlled test evidence |

**First execution focus:** password recovery diagnosis and exact-head Ads Gate failure triage can proceed in parallel. Vercel integration must wait for the selected candidate lineage; production changes remain out of scope.

---

## 11. Known exclusions and non-goals

- Do not rebuild modules already implemented unless the acceptance test exposes a real defect.
- Do not merge all open PRs or use PR count as a closure metric.
- Do not weaken a requirement to convert a red status to green.
- Do not use synthetic customer records as proof of genuine customer adoption or revenue.
- Do not promote a Preview because it is READY.
- Do not pay for additional Vercel capacity without approval.
- Do not treat documentation as an operating control or legal opinion.
- Do not infer production state from source code or stale historical matrices.

---

## 12. Change control

This blueprint is a working baseline, not an immutable scope freeze. Changes require:
- requirement ID and reason;
- customer/business impact;
- evidence or decision owner;
- dependency and risk assessment;
- whether the change affects launch-essential scope;
- acceptance test and approver.

**The destination is stable; implementation choices may change.** The shortest safe route may change as evidence reveals root causes, but the acceptance standard must not be weakened to make progress appear faster.


## 13. Integrated engineering standard — ACES-001

ACES-001 (Avenize Complete Engineering Standard) is the integrated engineering discipline standard for this blueprint. It preserves this document as the business-destination authority, ACE-001 as evidence-driven orchestration, and Mouse → Maize → Cheese as the execution method.

The standard combines systems, requirements, reliability, verification/validation, release, operations, security, performance, configuration/change, risk and evidence engineering. It reuses existing domain CI controls and adds a narrow policy-integrity check; that check does not certify product or production readiness.

- Standard: [ACES-001](../engineering/AVENIZE_COMPLETE_ENGINEERING_STANDARD.md)
- Machine-readable contract: [engineering-standard.contract.json](../engineering/engineering-standard.contract.json)
- Work-item template: [ENGINEERING_WORK_ITEM_TEMPLATE.md](../engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md)

All high-risk actions retain their existing explicit-approval boundaries. The standard does not authorise production cutover, DNS changes, production migrations, customer-data mutations, live payments, secret disclosure or paid platform upgrades.
