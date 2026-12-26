# ISMS Risk Treatment Plan

**Document ID:** ISMS-RTP-001  
**Version:** 0.1 (proposed)  
**Status:** DRAFT — risk-owner assignment and management approval pending  
**Related register:** ISMS-RISK-REGISTER.md

## 1. Purpose and status

This plan converts assessed information-security risks into accountable treatment actions. It is a planning baseline, not evidence that treatment has been completed. Risk ratings in the related register are provisional until validated against current architecture, environments, threat information and business impact.

## 2. Treatment rules

For each risk, the owner must select one or more of:
- **Modify:** implement controls to reduce likelihood and/or impact.
- **Avoid:** stop or redesign the activity that creates the risk.
- **Share:** transfer or share defined exposure contractually or through insurance; accountability is not eliminated.
- **Retain:** accept residual risk through an authorized, documented decision.

Every treatment record must contain risk ID, inherent rating, selected option, action, accountable owner, due date, required resources, expected residual rating, verification method, evidence locator, status and approval. No risk is accepted by silence, lack of ownership or expired deadlines.

## 3. Priority treatment backlog

| Risk ID / theme | Priority | Required treatment outcome | Minimum verification evidence | Owner |
|---|---|---|---|---|
| RSK-DATA-001 — tenant isolation | Critical | Establish complete tenant-boundary inventory; enforce server-side authorization; test cross-tenant read/write/export/storage paths | Adversarial negative tests, RLS/policy review, exact-SHA results, independent reviewer | Engineering security owner — unassigned |
| RSK-IAM-001 — identity and access | Critical | Harden authentication, recovery, privileged access, session lifecycle, abuse throttling and leaver revocation | Configuration review, negative tests, access review and revocation records | IAM owner — unassigned |
| RSK-SDLC-001 — source security findings | High | Re-run current scanners; triage every finding; remediate or formally accept with compensating controls | Exact-SHA scanner artifacts, finding dispositions and retests | Engineering owner — unassigned |
| RSK-SDLC-002 — dependency exposure | High | Reconcile lockfiles and deployed dependency graph; update vulnerable dependencies safely | Reproducible audit, SBOM/dependency report, tests and deployment provenance | Engineering owner — unassigned |
| RSK-SDLC-003 — input validation / mass assignment | High | Define server-side schemas and authorization for sensitive mutations | Route inventory, negative tests, code review and API test results | Product engineering — unassigned |
| RSK-SDLC-004 — release reproducibility | High | Make builds deterministic and deployments traceable to reviewed source | Reproducible build evidence, CI checks, commit-to-deployment mapping | Release owner — unassigned |
| RSK-PRIV-001 — privacy rights | High | Implement request intake, identity verification, routing, response deadlines and evidence | Tested rights workflow, register and sample synthetic-case audit | Privacy owner — unassigned |
| RSK-PRIV-002 — consent enforcement | High | Prove consent state governs all applicable tracking and withdrawal stops future collection | Network-level reject/grant/withdrawal tests on exact release | Privacy + engineering — unassigned |
| RSK-PRIV-003 — processing roles / transfers | High | Map controller/processor roles, subprocessors, data locations and transfer mechanisms | Data-flow map, contracts, transfer assessment and counsel review | Privacy/legal — unassigned |
| RSK-DATA-002 — retention and deletion | High | Define retention by data class and implement verifiable deletion/expiry | Approved schedule, automated/manual deletion tests and audit logs | Data owner — unassigned |
| RSK-VND-001 — supplier assurance | High | Inventory critical suppliers; assess security, privacy, resilience and exit dependencies | Due diligence, DPAs/contracts, assurance records and reassessment | Supplier owner — unassigned |
| RSK-IR-001 — incident response | High | Assign response roles, escalation, evidence preservation and notification assessment | Approved playbook, tabletop exercise and corrective actions | Incident lead — unassigned |
| RSK-BCP-001 — backup / recovery | High | Establish backup coverage, protection, RPO/RTO and tested restoration | Configuration evidence, restore test and business sign-off | Operations owner — unassigned |
| RSK-GOV-001 — governance | High | Approve scope, policy, roles, objectives, risk appetite and management review | Signed approvals, appointment register and minutes | Top management |
| RSK-ADS-001 — advertising/analytics gate | High | Preserve consent gating, event integrity and release hard gates | Exact-SHA automated tests, browser/network evidence and independent review | Product/engineering — unassigned |

Risk IDs above must be reconciled with the authoritative register before treatment tickets are created. If an ID does not match, correct this plan rather than silently creating a duplicate risk.

## 4. Treatment sequencing

### Wave 0 — governance and scope
- Verify legal entity, scope boundary, people, locations, systems, data and suppliers.
- Approve ISMS scope, policy, objectives, risk methodology and delegated authority.
- Assign risk and control owners.

### Wave 1 — critical safeguards
- Tenant isolation and authorization.
- Authentication, recovery, privileged access and abuse prevention.
- Confirm current critical/high vulnerability exposure.
- Establish incident escalation and evidence preservation.

### Wave 2 — operational control
- Secure SDLC, dependency management, release traceability and input validation.
- Logging, backup and restoration.
- Supplier assurance and continuity dependencies.

### Wave 3 — privacy and assurance
- Processing inventory, legal applicability, roles and transfer assessment.
- Rights, consent, retention and deletion controls.
- Internal audit, corrective actions and management review.

## 5. Risk acceptance

A risk acceptance record must include:
- Exact risk and affected assets/processes.
- Current evidence and uncertainty.
- Inherent and residual rating with rationale.
- Alternatives considered and compensating controls.
- Business rationale, impact and expiry date.
- Named accepting authority and date.
- Monitoring trigger and reassessment date.

Critical residual risks require explicit top-management approval and cannot be accepted where doing so would breach law, contract or a mandatory release gate. A risk acceptance does not convert an unmet legal obligation into compliance.

## 6. Tracking and reporting

The ISMS Manager should report monthly:
- Open actions by priority and age.
- Critical/high risks without named owners.
- Overdue treatments and accepted residual risks.
- Evidence quality and independent verification status.
- Changes in risk rating and assumptions.

Statuses: NOT STARTED, IN PROGRESS, IMPLEMENTED—UNVERIFIED, VERIFIED, ACCEPTED (with approval), BLOCKED, CLOSED. CLOSED requires verification evidence and authorized closure.

## 7. Approval

Risk treatment plan approval: **Pending top-management approval**  
Risk-owner assignments: **Pending**  
Resource commitments and due dates: **Pending**
