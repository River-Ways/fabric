# Unified Control Register to ISO 27001 SoA Reconciliation

**Document ID:** ISMS-XWALK-001  
**Version:** 0.1 (initial reconciliation)  
**Status:** DRAFT — control-owner validation and framework review required  
**Sources:** UNIFIED-CONTROL-REGISTER.md; ISO27001-2022-STATEMENT-OF-APPLICABILITY.md

## 1. Purpose

This crosswalk identifies where the existing integrated control catalogue maps to ISO/IEC 27001:2022 Annex A and where Annex A controls are not yet represented by a sufficiently specific internal control objective. It prevents the SoA's 93-row inventory from being mistaken for 93 implemented controls.

## 2. Reconciliation result

- The SoA contains 93 unique Annex A control IDs: 37 organizational (5.1–5.37), 8 people (6.1–6.8), 14 physical (7.1–7.14) and 34 technological (8.1–8.34).
- The unified register is a higher-level control catalogue, not a one-to-one list of Annex A controls.
- Existing mappings are indicative and must be validated against the current licensed standard, actual risks and scope.
- A mapped reference does not prove implementation, applicability or operating effectiveness.
- Controls not specifically represented in the unified register must be added to the detailed control design or explicitly linked to an existing control with a documented rationale.

## 3. Existing integrated control coverage

| Unified control ID | Current objective | Annex A mapping in current register | SoA relationship | Reconciliation action |
|---|---|---|---|---|
| GOV-01 | Approved security policy, objectives and accountability | A.5.1–A.5.4 | Organizational governance | Expand to policy review, roles, management responsibilities and segregation |
| GOV-02 | Risk assessment and treatment process | A.5.7 | Threat intelligence / risk input | Map risk method, risk treatment, acceptance and monitoring explicitly |
| GOV-03 | Defined ISMS scope and interested parties | Clauses 4.1–4.4 | ISMS context; not an Annex A control | Retain clause mapping; do not treat as Annex A coverage |
| GOV-04 | Management review and internal audit | Clauses 9–10 | ISMS performance evaluation | Retain clause mapping; define independent audit and management review evidence |
| IAM-01 | Unique identities and strong authentication | A.5.16, A.5.17, A.8.5 | Identity and authentication | Expand to A.5.16–A.5.18 and A.8.2–A.8.5 as relevant |
| IAM-02 | Least privilege and role-based access | A.5.15, A.5.18, A.8.2, A.8.3 | Access control | Add access restriction, privileged utility and source-code access links |
| IAM-03 | Tenant isolation across all data paths | A.5.15, A.8.3, A.8.22 | Tenant boundary and information access | Explicitly cover all data paths and architecture/network segregation where relevant |
| IAM-04 | Workforce joiner/mover/leaver and periodic recertification | A.5.18, A.6.5 | People lifecycle and access rights | Add A.6.1–A.6.8 people controls where relevant |
| IAM-05 | Privileged/service-account governance | A.5.16, A.5.18, A.8.2 | Privileged access | Add privileged utility program, service identity and secret lifecycle controls |
| SDLC-01 | Secure development lifecycle and threat modelling | A.5.8, A.8.25–A.8.29 | Engineering lifecycle | Expand to requirements, architecture, coding, testing, outsourced development and test data |
| SDLC-02 | Vulnerability and dependency management | A.8.8, A.8.19 | Vulnerability and software installation | Add malware, configuration, capacity and supply-chain control coverage |
| SDLC-03 | Change, release and rollback control | A.8.32 | Change management | Add environment separation, operational software installation and audit-test safeguards |
| DATA-01 | Data classification, inventory and minimization | A.5.9, A.5.12, A.5.13, A.5.34 | Asset and information classification | Add acceptable use, labelling, transfer, records and privacy-specific controls |
| DATA-02 | Encryption and key management | A.8.24 | Cryptography | Include key custody, rotation, cryptographic use and approved transfer channels |
| DATA-03 | Retention and secure disposal | A.5.33, A.8.10 | Records and deletion | Expand to media, equipment disposal, backups and supplier deletion |
| DATA-04 | Backup protection and restoration | A.8.13, A.8.14 | Backup and redundancy | Add continuity, disruption security and ICT readiness |
| LOG-01 | Security event logging and audit trail integrity | A.8.15, A.8.16 | Logging and monitoring | Add clock synchronization, evidence collection and event reporting |
| IR-01 | Incident response and security event handling | A.5.24–A.5.28 | Incident management | Include preparation, assessment, response, learning and evidence |
| IR-02 | Breach assessment and notification workflow | A.5.24–A.5.28 | Legal notification process | Map to privacy law obligations and counsel-approved jurisdictional decision trees |
| AV-01 | Availability objectives and continuity planning | A.5.29, A.5.30, A.8.14 | Resilience | Add capacity, utility, network service and redundancy controls |
| VND-01 | Supplier/subprocessor inventory and due diligence | A.5.19–A.5.23 | Supplier and cloud controls | Add supplier agreements, ICT supply chain and service-change monitoring |
| PRIV-01 | Processing purposes, roles and lawful-basis governance | A.5.31, A.5.34 | Legal and privacy requirements | Link to data-flow register and jurisdictional legal register |
| PRIV-02 | Privacy notices accurate and aligned with actual processing | A.5.34 | Transparency | Map notice controls to actual data collection and vendor disclosures |
| PRIV-03 | Data subject rights intake and fulfilment | A.5.34, A.8.10 | Privacy rights | Include processor assistance, identity verification, deletion and response evidence |
| PRIV-04 | Consent and preference enforcement | A.5.34 | Consent / preference | Add browser-level reject, withdrawal, storage and network proof |
| PRIV-05 | International transfer controls | A.5.14, A.5.23, A.5.31 | Information transfer and cloud suppliers | Add transfer mapping, mechanisms, assessments and legal review |
| PRIV-06 | DPIA/privacy impact screening | A.5.8, A.5.34 | Privacy risk assessment | Define screening triggers, approvals and DPIA records |
| PRIV-07 | Privacy by design/default | A.5.34 | Product design | Embed privacy requirements, minimization and default settings in SDLC |
| AI-01 | AI system/provider inventory and risk classification | A.5.8, A.5.23, A.5.34 | AI-related processing and supplier risk | Confirm AI feature inventory; add AI controls if any are in scope |
| ASSUR-01 | Evidence collection, retention and auditor traceability | Clauses 9–10 | Evidence and audit | Define integrity, provenance, retention, reviewer and auditor access |
| ASSUR-02 | Independent SOC 2 examination | Trust Services Criteria | External assurance objective | Not an Annex A control; manage as assurance programme deliverable |
| ASSUR-03 | Independent ISO 27001 certification | Clauses 4–10 and SoA | External certification objective | Not an Annex A control; manage as external certification deliverable |

## 4. Coverage gaps requiring decomposition or new control objectives

The following Annex A areas do not yet have sufficiently explicit, standalone objectives in the integrated register. Some may be addressed by existing broad controls, but that relationship must be documented and tested rather than assumed:

- **Organizational:** authority/specialist contacts (A.5.5–A.5.6); acceptable use and asset return (A.5.10–A.5.11); information transfer (A.5.14); supplier agreement and change oversight (A.5.20–A.5.22); legal/IP/records requirements (A.5.31–A.5.33); independent review, compliance and operating procedures (A.5.35–A.5.37).
- **People:** screening, engagement terms, awareness, disciplinary process, confidentiality, remote working and event reporting (A.6.1–A.6.8).
- **Physical:** all A.7.1–A.7.14 require an applicability assessment based on actual premises, endpoints, hosting and supplier responsibility. Do not mark controls excluded solely because the service is cloud-hosted.
- **Technological:** capacity, malware, configuration, deletion, masking, leakage prevention, redundancy, clock sync, privileged utilities, network controls, web filtering, outsourced development, environment separation, test information and audit-test protection (A.8.6–A.8.7, A.8.9–A.8.12, A.8.14, A.8.17–A.8.23, A.8.30–A.8.34).

## 5. Required remediation

1. Decompose the unified catalogue into testable control statements with owner, frequency, procedure and evidence.
2. Add explicit sub-controls or mappings for the coverage gaps above.
3. Reconcile each of the 93 SoA rows to one or more detailed control IDs, or document a justified standalone control.
4. Confirm applicability and implementation status from scope and risk evidence.
5. Ensure every applicable control has an owner, implementation reference, test, evidence locator and review cadence.
6. Have a competent independent reviewer check the crosswalk and top management approve the SoA.

## 6. Approval

Control mapping review: **Pending**  
Framework validation: **Pending**  
Top-management approval: **Pending**
