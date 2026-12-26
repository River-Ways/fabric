# Avenize Unified Control Register — Initial Control Catalogue

**Programme:** Global SOC 2 / AICPA Trust Services Criteria / ISO/IEC 27001:2022 / GDPR and applicable privacy laws
**Baseline:** `ee853666ec98fde08273db0f83dad35f6829b227`
**Status:** Initial catalogue; not a completed gap assessment, audit opinion, SoA, or legal determination.

## How to use this register

Each control must be decomposed into testable requirements and recorded with: control ID, framework mapping, applicability, system boundary, owner, implementation reference, evidence reference, test procedure, test date/period, result, exception, remediation owner/due date and reviewer.

The rows below are control objectives, not claims that Avenize already satisfies them. Framework mappings are working crosswalks and must be validated against the licensed/current criteria and counsel's applicability analysis.

| ID | Control objective | SOC 2 mapping (indicative) | ISO 27001:2022 mapping (indicative) | Evidence/test expected | Initial status |
|---|---|---|---|---|---|
| GOV-01 | Approved security policy, objectives and accountability | CC1, CC2 | Clauses 4–6; A.5.1–A.5.4 | Approved policies, owners, review history | NOT STARTED |
| GOV-02 | Risk assessment and treatment process | CC3 | Clause 6; A.5.7 | Risk methodology, risk register, treatment approvals | NOT STARTED |
| GOV-03 | Defined ISMS scope and interested parties | CC1 | Clauses 4.1–4.4 | Scope statement, context and boundary rationale | NOT STARTED |
| GOV-04 | Management review and internal audit | CC1, CC4 | Clauses 9–10 | Audit plan, management minutes, corrective actions | NOT STARTED |
| IAM-01 | Unique identities and strong authentication | CC6 | A.5.16, A.5.17, A.8.5 | MFA configuration, auth tests, recovery tests | IMPLEMENTED — UNVERIFIED |
| IAM-02 | Least privilege and role-based access | CC6 | A.5.15, A.5.18, A.8.2, A.8.3 | Role matrix, access review, negative authorization tests | IMPLEMENTED — UNVERIFIED |
| IAM-03 | Tenant isolation across all data paths | CC6, CC7 | A.5.15, A.8.3, A.8.22 | Two-tenant tests across DB, RPC, storage, exports, search and APIs | IMPLEMENTED — UNVERIFIED |
| IAM-04 | Workforce joiner/mover/leaver and periodic recertification | CC6 | A.5.18, A.6.5 | Provision/deprovision records and quarterly reviews | NOT STARTED |
| IAM-05 | Privileged/service-account governance | CC6 | A.5.16, A.5.18, A.8.2 | Service identity inventory, scoped grants, break-glass logs | NOT STARTED |
| SDLC-01 | Secure development lifecycle and threat modelling | CC8 | A.5.8, A.8.25–A.8.29 | Threat models, secure design reviews, PR evidence | IMPLEMENTED — UNVERIFIED |
| SDLC-02 | Vulnerability and dependency management | CC7 | A.8.8, A.8.19 | Scanner runs, SBOM, triage and remediation SLA evidence | IMPLEMENTED — UNVERIFIED |
| SDLC-03 | Change, release and rollback control | CC8 | A.8.32 | Approved changes, CI evidence, release SHA, rollback test | IMPLEMENTED — UNVERIFIED |
| DATA-01 | Data classification, inventory and minimization | C1, P1 | A.5.9, A.5.12, A.5.13, A.5.34 | Data inventory, flow map, classification and minimization review | NOT STARTED |
| DATA-02 | Encryption and key management | CC6, C1 | A.8.24 | TLS/config evidence, at-rest evidence, key custody/access/rotation tests | IMPLEMENTED — UNVERIFIED |
| DATA-03 | Retention and secure disposal | P4, C1 | A.5.33, A.8.10 | Approved schedule, deletion tests, backup expiry evidence | GAP |
| DATA-04 | Backup protection and restoration | A1 | A.8.13, A.8.14 | Backup configuration, restore exercise, RPO/RTO evidence | NOT STARTED |
| LOG-01 | Security event logging and audit trail integrity | CC7 | A.8.15, A.8.16 | Event samples, access restrictions, alert and tamper tests | IMPLEMENTED — UNVERIFIED |
| IR-01 | Incident response and security event handling | CC7 | A.5.24–A.5.28 | Approved plan, incident register, tabletop and lessons learned | NOT STARTED |
| IR-02 | Breach assessment and notification workflow | P6 | A.5.24–A.5.28 | Jurisdiction decision trees, counsel review, exercise evidence | LEGAL REVIEW REQUIRED |
| AV-01 | Availability objectives and continuity planning | A1 | A.5.29, A.5.30, A.8.14 | BIA, continuity/DR plans, tested recovery objectives | NOT STARTED |
| VND-01 | Supplier/subprocessor inventory and due diligence | CC9, C1 | A.5.19–A.5.23 | Vendor register, contracts, security reports, review records | GAP |
| PRIV-01 | Processing purposes, roles and lawful-basis governance | P1, P2 | A.5.31, A.5.34 | ROPA/data map, controller/processor analysis, counsel-approved basis | LEGAL REVIEW REQUIRED |
| PRIV-02 | Privacy notices accurate and aligned with actual processing | P1, P2 | A.5.34 | Notice-to-data-flow review, version and approval history | GAP |
| PRIV-03 | Data subject rights intake and fulfilment | P3, P4 | A.5.34, A.8.10 | Synthetic access/correction/export/erasure request end-to-end evidence | GAP |
| PRIV-04 | Consent and preference enforcement | P5 | A.5.34; relevant ePrivacy obligations | Browser/network tests for reject, granular consent, withdrawal and reload | IMPLEMENTED — UNVERIFIED |
| PRIV-05 | International transfer controls | P1, P2 | A.5.14, A.5.23, A.5.31 | Transfer map, mechanism, assessment and supplementary measures | LEGAL REVIEW REQUIRED |
| PRIV-06 | DPIA/privacy impact screening | P1 | A.5.8, A.5.34 | Screening criteria, completed DPIAs where triggered | NOT STARTED |
| PRIV-07 | Privacy by design/default | P1, P2 | A.5.34 | Design reviews, minimization/default settings and approvals | NOT STARTED |
| AI-01 | AI system/provider inventory and risk classification | P1, CC3 | A.5.8, A.5.23, A.5.34 | Feature/provider register, data handling terms, human oversight review | NOT STARTED |
| ASSUR-01 | Evidence collection, retention and auditor traceability | CC4, CC5 | Clauses 9–10 | Evidence index with source, SHA, period, owner, reviewer and integrity | NOT STARTED |
| ASSUR-02 | Independent SOC 2 examination | Applicable TSC | N/A | CPA engagement, scope, tests and issued report | NOT STARTED |
| ASSUR-03 | Independent ISO 27001 certification | Applicable TSC | Clauses 4–10 and applicable Annex A controls | Accredited certification body audit and certification decision | NOT STARTED |

## Status cautions

- SOC 2 criteria labels above are indicative control-family mappings, not a formal auditor crosswalk. The selected Trust Services Criteria and control descriptions must be finalized with the CPA firm.
- ISO Annex A references are indicative. The SoA must document all 93 Annex A controls, applicability, inclusion/exclusion rationale and implementation status, alongside any necessary controls determined by risk treatment.
- GDPR articles and local-law duties must be mapped to actual processing and jurisdictional triggers. No general “GDPR certified” state is represented here.
- The five SOC 2 Trust Services Criteria are Security, Availability, Processing Integrity, Confidentiality and Privacy. Security is the common criterion; the others are included based on scope and commitments.
