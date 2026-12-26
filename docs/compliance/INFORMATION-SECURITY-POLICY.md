# Avenize Information Security Policy

**Document ID:** SEC-POL-001  
**Version:** 0.1 (proposed; not approved)  
**Effective date:** Not effective until approved  
**Policy owner:** ISMS Manager (role to be assigned)  
**Approval authority:** Founder / top management  
**Review cycle:** At least annually and upon material change

## 1. Policy statement

Avenize will establish, operate, maintain and continually improve an information security management system proportionate to the risks affecting its product, customers, workforce, suppliers and business operations.

Information security is a shared responsibility. Decisions must protect confidentiality, integrity and availability, respect privacy and contractual obligations, and be supported by evidence. Delivery speed or commercial pressure does not justify bypassing required security controls.

This policy is proposed and does not represent a claim of current certification or complete control effectiveness.

## 2. Objectives and commitments

Top management intends to:
1. Identify information assets, owners, threats, vulnerabilities and interested-party requirements.
2. Assess information-security risks using an approved, repeatable method.
3. Treat risks through documented controls, accountable owners, deadlines and verification.
4. Restrict access according to business need, least privilege and separation of duties.
5. Protect customer information and enforce tenant isolation at application and data layers.
6. Build, test, review and release software through controlled and traceable processes.
7. Manage suppliers and cloud services through due diligence, contracts and ongoing review.
8. Detect, report, investigate and learn from security incidents.
9. Maintain backup, restoration and continuity arrangements appropriate to service risks.
10. Meet applicable legal, regulatory, contractual and privacy obligations.
11. Provide appropriate security awareness and role-specific training.
12. Measure objectives, audit the ISMS, conduct management reviews and continually improve.

## 3. Scope

This policy applies to all personnel, contractors and third parties who are authorized to access Avenize information or systems within the approved ISMS scope. It applies to information in all forms and to systems, environments, endpoints, facilities and supplier interfaces included in that scope.

The authoritative boundary is the approved ISMS Scope and Context document. Until that document is approved, this policy remains a proposal.

## 4. Mandatory principles

### 4.1 Governance and risk
- Security risks must be recorded, assessed, assigned and treated.
- Risk acceptance requires documented rationale, an authorized decision-maker, residual-risk visibility and an expiry/review date.
- No risk is accepted merely because an owner is missing or a deadline passed.
- Exceptions must be time-bound, scoped, approved and monitored.

### 4.2 Identity and access
- Each person must use an individually attributable identity; shared accounts are prohibited except where technically necessary and explicitly controlled.
- Access must be least-privilege, role-based where practical, and removed promptly when no longer required.
- Privileged access requires stronger protection, limited membership and periodic review.
- Authentication, recovery, session management and abuse controls must be tested.
- Access grants, changes, reviews and revocations must be recorded.

### 4.3 Data protection
- Information must be classified and handled according to sensitivity, purpose and legal/contractual requirements.
- Customer tenants must be isolated; authorization must be enforced server-side, not trusted to client-supplied identifiers or UI state.
- Collection must be limited to documented purposes; retention and deletion must be defined and implemented.
- Personal data rights, consent and objection workflows must be operational where applicable.
- Secrets, credentials and sensitive personal data must not be committed to source control or exposed in logs, tickets or evidence artifacts.

### 4.4 Secure engineering and change
- Changes must be attributable, reviewed and tested before release according to risk.
- Dependencies, source code, build outputs and deployment configuration must be assessed for security risks.
- Production and non-production environments must be separated appropriately.
- Security findings must be triaged, assigned, remediated or formally risk-accepted.
- Release evidence must identify the exact commit, environment, tests and approver.
- Emergency changes must be retrospectively reviewed and documented.

### 4.5 Operations, monitoring and resilience
- Security-relevant events must be logged with appropriate access, integrity and retention safeguards.
- Alerts must have an accountable responder and escalation path.
- Backups must be protected and restoration tested; backup existence alone is not proof of recoverability.
- Incident response must include triage, containment, evidence preservation, notification assessment and lessons learned.
- Continuity and recovery objectives must be defined from business impact analysis and tested.

### 4.6 Suppliers
- Suppliers must be assessed before onboarding and periodically according to risk.
- Contracts must address security, confidentiality, privacy, breach notification, subprocessors, data location, deletion and exit assistance as applicable.
- Shared-responsibility controls must be explicitly allocated and verified.

### 4.7 People and physical security
- Personnel must receive security responsibilities and appropriate awareness training.
- Joiner, mover and leaver processes must govern access.
- Physical safeguards must be applied to locations and devices within scope.
- Suspected policy violations must be reported through an approved channel.

## 5. Responsibilities

- **Founder / top management:** approve policy, scope, objectives, risk appetite, resources and material residual-risk acceptance; review ISMS performance.
- **ISMS Manager:** coordinate the ISMS, risk register, control register, evidence, audits, corrective actions and reporting. Appointment pending.
- **Control owners:** implement and evidence assigned controls; report failures and changes.
- **Engineering and operations:** apply secure development, access, change, monitoring, backup and incident controls.
- **Privacy / legal owner:** maintain legal applicability, processing roles, notices, contracts and rights/incident advice. Appointment pending; qualified counsel required where appropriate.
- **All personnel and contractors:** follow this policy, protect credentials and information, complete training and report suspected incidents.
- **Suppliers:** meet contractual security and privacy obligations and cooperate with assurance and incident processes.

These are role definitions, not evidence that individuals have been appointed.

## 6. Compliance, exceptions and consequences

Non-compliance must be reported, assessed and addressed through documented corrective action. Exceptions require written justification, risk assessment, compensating controls, owner, approver, expiry and review date. Employment, contractor and supplier consequences must follow applicable law and contract; this policy does not invent disciplinary terms.

## 7. Measurement and review

Policy effectiveness will be assessed through defined security objectives and KPIs, risk treatment progress, access reviews, vulnerability remediation, incident metrics, recovery tests, supplier reviews, internal audits and management reviews. Measures must distinguish implementation from tested operating effectiveness.

The policy must be reviewed at least annually and after material changes or significant incidents. Updates require approval and communication to relevant parties.

## 8. Approval record

| Approver | Name | Signature / recorded approval | Date |
|---|---|---|---|
| Founder / top management | Pending | Pending | Pending |

**Until approval is recorded, this document is a draft and is not an effective organizational policy.**
