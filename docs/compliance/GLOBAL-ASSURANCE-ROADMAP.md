# Avenize Global Security, Privacy & Assurance Programme

**Baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227` (2026-12-26)
**Working branch:** `compliance/global-assurance-foundation-20261226`
**Programme scope:** Global SaaS; Nigeria NDPA, EU/EEA GDPR and ePrivacy, UK GDPR/PECR, applicable US federal/state privacy and breach laws, and market-entry assessments for other jurisdictions.
**Assurance objectives:** SOC 2 Type I followed by Type II; ISO/IEC 27001:2022 certification; GDPR and other applicable privacy-law operational compliance.
**Status:** FOUNDATION IN PROGRESS — no certification or legal-compliance claim is made by this document.

## 1. Governing principles

1. One integrated Information Security Management System (ISMS) and privacy management system; map shared controls to each applicable framework rather than maintaining duplicate programmes.
2. Evidence before claims. A control is not VERIFIED because a policy, migration, component, or test file exists.
3. Separate design, implementation, operation, effectiveness, external attestation, and certification.
4. Fail closed for tenant boundaries, privileged access, consent, secrets, and audit evidence.
5. No real customer data, production mutations, credential changes, paid services, merges, or deployments as part of this foundation work without separate explicit authorization.
6. Unknown business/legal facts remain explicit founder/counsel dependencies.
7. The programme is global in scope, but legal applicability is determined per jurisdiction, service, customer, data-subject, and processing activity—not by a blanket worldwide assertion.

## 2. Assurance outcomes and correct terminology

| Objective | Outcome | What it is not |
|---|---|---|
| SOC 2 Type I | Independent CPA examination/report on control design and implementation at a point in time | A certification |
| SOC 2 Type II | Independent CPA examination/report on design and operating effectiveness over a defined period | A certification or a substitute for continuous controls |
| AICPA Trust Services Criteria | Criteria used to scope/evaluate SOC 2 controls: Security, Availability, Processing Integrity, Confidentiality, Privacy | A separate certificate |
| ISO/IEC 27001:2022 | Certification of the defined ISMS scope by an appropriately accredited certification body | Certification of every product, entity, vendor, or customer environment |
| GDPR / other privacy laws | Demonstrable legal and operational compliance for applicable processing | A general-purpose GDPR certificate |

SOC 2 scope and selected Trust Services Criteria must be agreed with the independent CPA firm. ISO scope, Statement of Applicability (SoA), risk treatment and certification boundaries must be approved through the ISMS. Type II observation period is set with the auditor; do not promise a date until readiness and auditor requirements are known.

## 3. Workstreams

### WS-0 — Scope, governance and evidence model
- Confirm contracting/legal entity, service boundaries, locations, customer categories, data subjects, hosting, subprocessors, support and operational teams.
- Establish ISMS policy, security objectives, risk methodology, risk register, asset register, data inventory, processing records, vendor register, exception register and management review.
- Appoint accountable control owners and approve roles/authority.
- Define evidence retention, integrity, access, timestamps, provenance and auditor read-only access.
- Deliverable: approved scope statement, governance charter, risk methodology, initial registers.

### WS-1 — Identity, access and tenant isolation
- MFA for workforce and privileged accounts; strong customer authentication and recovery controls.
- RBAC/least privilege, joiner-mover-leaver process, periodic access recertification, service-account inventory and break-glass governance.
- Prove tenant isolation across database RLS, RPCs, Edge Functions, storage, exports, search, reports, logs and admin surfaces using synthetic two-tenant tests.
- Verify session lifecycle, token handling, privileged operation authorization and rate limits.
- No access-control claim based on static policy presence alone.

### WS-2 — Secure engineering and vulnerability management
- Threat modelling for sensitive features and trust boundaries.
- Security requirements, peer review, protected branches, dependency pinning/review, secret scanning, SAST, DAST, container/IaC scanning where relevant, SBOM and vulnerability remediation SLAs.
- Reproducible CI gates; record actual run IDs and outputs. A configured workflow with no allocated runner is BLOCKED, not PASS.
- Independent penetration test and tracked remediation before external assurance.

### WS-3 — Data protection and cryptography
- Data classification and inventory; minimize collection and default access.
- Verify TLS configuration, storage/database encryption, backup encryption, key custody, rotation, access logging and recovery. Do not assert algorithms or coverage until infrastructure evidence confirms them.
- Map production, staging, logs, telemetry, backups, support exports and vendor copies.
- Define retention by data category and purpose; prove deletion and backup-expiry behavior.
- Document data residency and cross-border transfer mechanisms with counsel.

### WS-4 — Logging, monitoring and incident response
- Centralized security-relevant audit events with actor, tenant, action, target, timestamp, result and correlation identifiers; protect logs from alteration and excess personal data.
- Alert on privileged access, authentication anomalies, tenant-boundary denials, secrets exposure, suspicious exports and production configuration drift.
- Incident response plan, severity matrix, on-call/escalation, evidence preservation, tabletop exercises and customer/regulator notification playbooks.
- Jurisdiction-specific breach deadlines and notification thresholds require counsel-approved decision trees.

### WS-5 — Availability, continuity and change management
- Backup inventory, encryption, access restrictions, recovery objectives, restore tests and evidence.
- Business impact analysis, disaster recovery and continuity plans; test failover/recovery assumptions.
- Change approval, separation of duties, emergency changes, release provenance and rollback evidence.
- Availability claims require measured service objectives and operating evidence.

### WS-6 — Privacy engineering and global legal obligations
- Record of processing activities / data inventory, purposes, lawful-basis analysis where required, controller/processor role analysis and notices.
- DPA and subprocessor terms; rights intake and verified access, correction, portability, objection and erasure workflows where applicable.
- Consent and preference controls for cookies, analytics, advertising and direct marketing according to each jurisdiction's rules.
- DPIA screening, transfer assessments/safeguards, retention schedules, privacy-by-design reviews and breach workflows.
- AI feature/provider inventory, input/output handling, transparency, human oversight and jurisdictional classification.
- NDPA, GDPR, UK GDPR, US state/federal and expansion-market applicability analyses; legal counsel signs off interpretations.

### WS-7 — Supplier and subprocessor assurance
- Complete vendor inventory with service, data categories, purpose, location, subprocessors, contract, DPA, security evidence, retention/deletion, incident terms and transfer basis.
- Risk-tier suppliers; review independent assurance reports and exceptions.
- No vendor or data-flow claim without contract/configuration evidence.

### WS-8 — Independent assurance
- Readiness assessment against SOC 2 Trust Services Criteria and ISO 27001 clauses/Annex A.
- Remediate gaps; collect period-of-operation evidence.
- Select independent CPA firm for SOC 2 and accredited ISO certification body; check independence, accreditation, scope and competence.
- SOC 2 Type I; then Type II after an auditor-agreed operating period.
- ISO Stage 1 and Stage 2 audits, close nonconformities, certification decision and ongoing surveillance.
- GDPR/privacy counsel review is separate from SOC/ISO assurance.

## 4. Stage gates

| Gate | Acceptance evidence | State |
|---|---|---|
| G0 Scope baseline | Entity/service scope, data map, vendor map, jurisdiction triggers, accountable owners | OPEN |
| G1 Control design | Risk assessment, policies, SoA draft, control-to-framework mapping | NOT STARTED |
| G2 Technical implementation | Controls in code/config and owner procedures | NOT STARTED |
| G3 Effectiveness | Automated tests, manual samples, negative controls, restore/tabletop evidence | NOT STARTED |
| G4 Independent readiness | Gap assessment and penetration-test remediation | NOT STARTED |
| G5 SOC 2 Type I / ISO Stage 1+2 | Independent reports/certification decision | NOT STARTED |
| G6 SOC 2 Type II | Agreed observation period and independent report | NOT STARTED |
| G7 Continuous assurance | Quarterly access/risk reviews, vendor review, internal audit, management review, surveillance | NOT STARTED |

## 5. Status vocabulary

- **VERIFIED:** requirement applicability is established and evidence proves the specified control operated as intended in the relevant environment and period.
- **IMPLEMENTED — UNVERIFIED:** code/config/procedure exists but effectiveness or production operation is not proven.
- **GAP:** required control is missing or inadequate.
- **BLOCKED:** verification cannot proceed because a named dependency or authorization is unavailable.
- **LEGAL REVIEW REQUIRED:** legal interpretation or sufficiency depends on counsel.
- **FOUNDER CONFIRMATION REQUIRED:** business facts or decisions are unknown.
- **NOT APPLICABLE:** supported by a documented scope/applicability rationale and approved by the responsible owner.
- **NOT STARTED:** no sufficient assessment yet.

Never turn a BLOCKED, NOT STARTED, or LEGAL REVIEW REQUIRED item into PASS.

## 6. Current baseline and known dependencies

The existing `docs/compliance/INTERNATIONAL-READINESS.md` is the inherited source-level baseline (assessment dated 2026-10-10); it is stale relative to this programme's 2026-12-26 repository baseline and must be refreshed through source inspection. It records, among other things, unverified contact/entity facts, privacy-rights fulfilment gaps, consent runtime verification, legal review dependencies and production/test evidence limitations.

The repository's existing compliance issue #432 remains the governing global privacy-readiness issue. This programme extends it into an integrated security/ISMS and independent-assurance track; it does not close #432.

Known inherited caution: historical repository evidence described GitHub Actions runner allocation failures and production access/configuration dependencies. Re-check current state before treating these as current blockers or as resolved.

## 7. Immediate execution sequence

1. Refresh repository and production baseline; identify current active compliance work, existing controls and duplicated documents.
2. Inspect auth, database RLS/grants, storage, Edge Functions, API routes, audit logs, encryption/configuration, backups, telemetry/consent, deletion/export, billing, AI features, vendor integrations and CI.
3. Build a requirement-to-evidence ledger with file paths/line ranges, tests, environment, exact commit, owner, status and remediation.
4. Prioritize exploitable P0/P1 technical gaps and add synthetic regression tests.
5. Establish ISMS governance and risk registers based on observed assets and data flows.
6. Obtain founder facts and qualified counsel decisions; do not invent them.
7. Execute independent readiness testing and then external assurance.

## 8. Release and authority boundary

This branch is a non-production compliance foundation. It must not be merged or deployed automatically. No production database changes, migrations, secret changes, DNS changes, payment actions, customer notifications, legal-term publication or external audit engagement are authorized by this document. Each requires its own explicit approval and evidence-backed plan.


## 9. Ads Gate integration — evidence observed 2026-12-26

The compliance programme is a dependency of Ads Gate issue #437, but certification milestones are not themselves the same as permission to begin advertising. Paid acquisition must not begin until the specific web acquisition path is safe, truthful, measurable and operationally supportable. SOC 2 Type II and ISO certification remain longer-running independent assurance outcomes; they must not be claimed before issuance.

### Current exact-SHA CI observations

The initial documentation PR #1115 triggered CI/security workflows against merge SHA `563da821e38d502fa337625d613d2d4d0c414c04`. At the time of review:

- The Avenize Brand Constitution workflow failed because `index.html` did not contain the legacy required brand line “The Avenue for Business”. This is a brand-governance mismatch requiring reconciliation with the currently approved brand constitution; do not restore rejected legacy copy merely to turn the gate green.
- Semgrep completed and reported 79 blocking findings across 1,538 tracked files. Findings have not yet been triaged from the uploaded JSON artifact; do not treat all 79 as confirmed exploitable vulnerabilities or ignore them.
- Production dependency audit failed with three high-severity findings: DOMPurify locked at 3.4.16 and React Router / React Router DOM locked at 7.18.4. The audit output says fixes are available. Patch versions must be selected, lockfile regenerated, and the full unit/typecheck/build suite run before closing.
- The 20-point launch security audit exited with code 2 and included WARN items for complete tenant-isolation proof, field-tampering/mass-assignment coverage, trusted server-side auth abuse throttling, bot protection on auth edges, and strict per-route input validation. These are not PASS results.
- The Operationalization workflow failed because its checks generated 11 tracked-file changes which were not committed back to the branch. Preserve and review the generated diffs; CI correctly refused to write them to contributor branches.
- The Brand Constitution, Semgrep, dependency audit, 20-point security audit and operationalization results are evidence from this run only. Re-run after remediation on the exact candidate SHA.
- Other CI, UX, ASAL-5, CodeQL and chain-verification jobs were still queued or in progress at the time of this snapshot. No overall CI pass is asserted.

### Ads launch hard gates

Before enabling paid acquisition, attach current exact-SHA evidence for all of the following:

1. Production app and marketing origins serve the intended current build; no placeholder auth configuration or broken signup/recovery journey.
2. No unresolved critical/high dependency or confirmed exploitable source-security finding; Semgrep findings triaged with dispositions and fixes.
3. Tenant isolation and authorization pass adversarial two-tenant tests across database, RPC, storage, search, exports and admin routes.
4. Authentication abuse protection, bot mitigation, session lifecycle and account recovery are verified.
5. Consent reject-all, granular choices, withdrawal, reload and tag-manager behavior pass real browser/network tests on every production origin and relevant region. No non-essential advertising/analytics request before the required consent; withdrawal stops future processing to the extent technically possible and vendor configuration honors consent state.
6. Privacy notice, cookie notice, terms, DPA and vendor/subprocessor disclosures match observed processing; official support/privacy/security contacts are confirmed monitored; legal review closes launch-market obligations.
7. Lead capture, attribution, signup, activation and payment conversion paths have verified end-to-end evidence. Never use fabricated payments or real customer data in tests.
8. Security monitoring, incident escalation, vulnerability reporting, backups and recovery have named owners and tested operational procedures.
9. Ads readiness gate, brand gate, CI, typecheck, unit, build, UX/accessibility and production smoke checks pass on the exact release candidate; blocked or skipped evidence is not PASS.
10. Founder approves the launch markets, ad platforms, campaign claims, tracking categories and any required regional exclusions.

### Separate from Ads Gate

SOC 2 Type I/II and ISO 27001 external audits require their own scopes, independent assessors, evidence periods and formal outcomes. Advertising can only be considered after the Ads Gate hard gates above are satisfied; it must not be represented as SOC 2/ISO certified or globally GDPR-compliant before the relevant independent outcome/legal analysis exists.
