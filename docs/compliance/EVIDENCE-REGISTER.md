# Avenize Assurance Evidence Ledger

**Programme:** Global SOC 2 / AICPA Trust Services Criteria / ISO/IEC 27001:2022 / applicable privacy laws  
**Baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227` (2026-12-26)  
**Working branch:** `compliance/global-assurance-foundation-20261226`  
**Status:** Initial evidence-control mechanism. This ledger does not assert that any control is effective, audited, certified, or legally compliant.

## 1. Evidence admission rules

An evidence item is admissible only when its record identifies:

- Evidence ID and linked control ID(s).
- Requirement and test objective; framework mapping is validated, not assumed.
- Source system and immutable locator (CI run, commit, configuration export, ticket, signed record, or auditor workpaper).
- Exact repository commit SHA and/or environment, as applicable.
- Collection timestamp in UTC, covered operating period, and collection method.
- Named producer/owner and independent reviewer.
- Integrity/provenance (source identifier, checksum or platform-native immutable ID where available).
- Result, limitations, exceptions, remediation owner and due date.
- Classification, permitted audience, retention rule and access restrictions.

Screenshots without source context, unanchored documents, test fixtures presented as production evidence, and statements without corroboration are not sufficient by themselves. Never place secrets, access tokens, customer personal data, payment data, or raw production records in this repository.

## 2. Status vocabulary

| Status | Meaning |
|---|---|
| NOT STARTED | No assessment or evidence collection has been completed. |
| BLOCKED | A named dependency prevents assessment or operation. |
| GAP | The required control is absent or inadequate based on assessment. |
| IMPLEMENTED — UNVERIFIED | An implementation reference exists, but operation/effectiveness is not proven. |
| EVIDENCE COLLECTED — REVIEW PENDING | Evidence is captured and awaiting independent review. |
| VERIFIED | The control operated as intended in the stated environment and period, with test and reviewer evidence. |
| EXCEPTION | A documented deviation with owner, risk acceptance authority, expiry and compensating controls. |
| NOT APPLICABLE | Approved applicability rationale is recorded; never use as a convenience status. |
| LEGAL REVIEW REQUIRED | Qualified counsel must determine interpretation, applicability or sufficiency. |

A control cannot be VERIFIED solely because a source file, policy, workflow, test, or migration exists. A passing test proves only the tested property in the tested environment and commit.

## 3. Evidence item schema

Create one row per independently reviewable evidence item. Split evidence that has different environments, periods, owners, or reviewers.

| Field | Required content |
|---|---|
| Evidence ID | Stable identifier, e.g. EVD-IAM-001 |
| Control ID | One or more IDs from `UNIFIED-CONTROL-REGISTER.md` |
| Requirement | Specific control statement and test objective |
| Framework mapping | Validated SOC 2 criterion / ISO clause or Annex A / applicable privacy duty |
| Source and locator | CI run URL, commit SHA/path, system export ID, ticket or signed record |
| Environment | Local / CI / preview / production / corporate process |
| Commit / version | Exact SHA, configuration version or policy revision |
| Collected at | UTC timestamp |
| Period covered | Start/end; use point-in-time only where appropriate |
| Method | Automated test, sample inspection, configuration review, interview, exercise, etc. |
| Result | Pass / fail / inconclusive / not run, with scope and sample size |
| Owner | Accountable control owner |
| Reviewer | Independent reviewer; identify independence limitations |
| Integrity | Immutable source ID and checksum where appropriate |
| Exceptions | Finding, impact, linked issue and compensating control |
| Remediation | Named owner, due date and retest evidence |
| Classification / retention | Sensitivity, access group and approved retention |
| Status | Use the vocabulary above |

## 4. Initial evidence queue

The following are intake records derived from the programme's initial repository/CI snapshot. They are not newly executed tests. Refresh every item against the exact candidate SHA before relying on it.

| Evidence ID | Control ID | Evidence required / observed lead | Initial status | Next action |
|---|---|---|---|---|
| EVD-IAM-001 | IAM-03 | Adversarial two-tenant proof across DB, RPC, storage, exports, search and APIs; prior launch audit warned that complete proof was missing | BLOCKED | Inventory every tenant-scoped path; build synthetic cross-tenant allow/deny matrix and run against isolated test environment |
| EVD-IAM-002 | IAM-01, IAM-02 | Auth, recovery, session and authorization tests; control register currently marks implementation unverified | IMPLEMENTED — UNVERIFIED | Capture exact-SHA tests and configuration evidence; include negative authorization and recovery abuse cases |
| EVD-SDLC-001 | SDLC-02 | Initial Semgrep run reported 79 blocking findings across 1,538 tracked files; not yet classified as confirmed exploitable vulnerabilities | BLOCKED | Retrieve raw artifact; triage each finding, record disposition, fix confirmed issues and rerun on exact SHA |
| EVD-SDLC-002 | SDLC-02 | Initial production dependency audit reported three high-severity findings involving DOMPurify 3.4.16 and React Router/DOM 7.18.4 | GAP | Verify current lockfile/advisories, patch safely, run tests/build and archive exact audit output |
| EVD-SDLC-003 | SDLC-03 | Initial operationalization workflow generated 11 tracked-file changes and failed because generated changes were not committed | BLOCKED | Inspect generated diff, determine deterministic source of drift, correct generators and rerun without CI write privileges |
| EVD-SDLC-004 | SDLC-01, SDLC-02 | Initial 20-point launch security audit warned on auth abuse throttling, bot mitigation, route input validation and field-tampering coverage | GAP | Map each warning to route/control/test; remediate and rerun complete audit |
| EVD-PRIV-001 | PRIV-03 | Privacy-rights fulfilment was identified as an inherited gap in the prior international-readiness assessment | GAP | Map access/correction/export/erasure workflows and test synthetic requests end-to-end, including backups and exceptions |
| EVD-PRIV-002 | PRIV-04 | Consent implementation exists but runtime reject/granular/withdraw/reload and network behavior remain unverified | IMPLEMENTED — UNVERIFIED | Run browser/network tests for each production origin and relevant region; preserve HAR/redacted event evidence |
| EVD-PRIV-003 | PRIV-01, PRIV-02, PRIV-05 | Processing roles, notices, transfer mechanisms and jurisdictional applicability require actual data-flow facts and counsel review | LEGAL REVIEW REQUIRED | Build processing inventory and vendor/location map; obtain counsel-approved role, lawful-basis and transfer decisions |
| EVD-DATA-001 | DATA-03 | Retention and secure disposal marked GAP in initial control register | GAP | Define category/purpose schedule; implement and test deletion, legal holds, backup expiry and vendor deletion evidence |
| EVD-VND-001 | VND-01 | Supplier/subprocessor inventory and due diligence marked GAP | GAP | Inventory service, data, purpose, locations, subprocessors, contract/DPA, assurance, incident and deletion terms |
| EVD-IR-001 | IR-01, IR-02 | Incident response and jurisdictional breach workflow evidence not yet established | NOT STARTED | Assign incident roles, approve playbooks and conduct a documented tabletop; counsel validates notification decisions |
| EVD-BCP-001 | DATA-04, AV-01 | Backup/restore, BIA, RPO/RTO and recovery exercise evidence not yet established | NOT STARTED | Inventory backup scope/configuration and run an authorized non-production restore exercise |
| EVD-GOV-001 | GOV-01, GOV-02, GOV-03, GOV-04 | Approved scope, accountable owners, risk methodology, internal audit and management review records not yet established | NOT STARTED | Establish governance approvals and record actual accountable people/roles; do not infer owners |

| EVD-DATA-002 | DATA-01, PRIV-01, PRIV-04 | Source-level integration discovery against baseline commit `ee853666ec98fde08273db0f83dad35f6829b227`: Supabase client/Edge Functions, Paystack and Paddle payment paths, Resend email subsystem, consent-gated GTM/GA4/Clarity/Meta references, optional Sentry and Cloudflare hosting references | EVIDENCE COLLECTED — REVIEW PENDING | Reconcile all references against current branch and deployed production/preview configuration; confirm actual data fields, providers, regions, retention and consent behavior |
| EVD-VND-002 | VND-01 | Source-level supplier/provider references in baseline commit `ee853666ec98fde08273db0f83dad35f6829b227`; this establishes code/document references only, not an active contract or production deployment | EVIDENCE COLLECTED — REVIEW PENDING | Obtain provider account/configuration exports, contracts/DPAs, subprocessor lists, assurance reports, data-region evidence and owner attestations |

## 5. Evidence collection workflow

1. Define the control requirement and applicability.
2. Define the test procedure, environment, sample, expected result and failure condition before running it.
3. Collect evidence from the source system; retain the native run/export identifier.
4. Record exact SHA/version, UTC time, scope, period and limitations.
5. Redact secrets and personal data without destroying the ability to verify provenance.
6. Have a reviewer other than the evidence producer assess completeness and result.
7. Record exceptions and link remediation work.
8. Retest after remediation and preserve both failed and passing evidence.
9. Reassess periodically and when a material system, vendor, data flow or legal scope changes.

## 6. Evidence integrity and access

- Evidence storage must be access-controlled, least-privilege, logged and protected against unauthorized alteration/deletion.
- Define retention and legal hold rules before collecting audit evidence; do not retain personal data indefinitely merely for audit convenience.
- Use synthetic data for security tests wherever possible.
- Keep raw CI artifacts in their source platform where practical; this ledger should point to immutable run IDs rather than duplicate sensitive artifacts.
- Auditor access must be read-only, time-bounded, approved and logged.
- Any evidence gap, missing period, unavailable runner, skipped job or inconclusive test remains visible as BLOCKED / NOT STARTED / inconclusive; it is never silently counted as PASS.

## 7. Review cadence and ownership

Control owners review evidence at the cadence defined by the control and at least quarterly for recurring assurance controls. The ISMS owner coordinates quarterly evidence completeness review, risk and exception review, internal audit planning and management review inputs. Actual people, deputies, approval authority and review dates must be confirmed and recorded; placeholders are not evidence of assignment.

## 8. Certification boundary

This ledger is an internal evidence-management aid. It is not a SOC 2 report, AICPA opinion, ISO certificate, GDPR/NDPA certification, legal opinion, penetration-test report, or substitute for an independent auditor or qualified privacy counsel.
