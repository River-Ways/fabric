# ISMS Scope and Context — Avenize

**Document ID:** ISMS-SCOPE-001  
**Version:** 0.1 (proposed; not approved)  
**As-of date:** 2026-12-26  
**Status:** DRAFT — management approval and factual validation required  
**Owner:** ISMS Manager (role to be assigned)  
**Approval authority:** Founder / top management

## 1. Purpose

This document proposes the organizational and technical boundary for an information security management system (ISMS) aligned to ISO/IEC 27001:2022. It records the context, interfaces, dependencies, assumptions and open decisions needed to establish a defensible scope under clauses 4.1–4.4.

This draft is not an assertion that an ISMS is fully implemented, that all controls operate effectively, or that Avenize is certified.

## 2. Proposed scope statement

> The proposed ISMS covers the design, development, operation, maintenance and support of the Avenize global business-management SaaS service, together with the people, processes, information, software, infrastructure, supplier relationships and management activities that are used to deliver and secure that service under the operating control of River Ways Enterprise, subject to verification of the contracting/legal entity and actual operating arrangements.

The proposed scope includes:
- Product engineering, source-code management, code review, build and release processes.
- Identity and access management for workforce and service access.
- SaaS application operation, tenant boundaries, application security and security monitoring.
- Data handling across collection, use, storage, access, export, retention and deletion.
- Customer support, incident intake, escalation and service communications.
- Supplier and cloud-service oversight where those services support Avenize.
- Security governance, risk management, business continuity and compliance evidence.

The final scope must name the legal entity/entities, services, locations, teams, systems and interfaces after validation. The statement above is a proposal, not an approved certification boundary.

## 3. Organizational context

### 3.1 Internal issues to validate
- The product is intended to serve businesses globally; actual markets, customer locations and launch regions must be evidenced.
- The service is developed and operated through a software repository and cloud/SaaS dependencies.
- Tenant isolation, authentication, authorization, secure release, privacy rights, consent enforcement, retention, vendor assurance, incident response and recovery are identified as material risk areas in the provisional ISMS risk register.
- Roles and control ownership are not yet evidenced as formally assigned.
- Existing engineering and security workflows may provide control evidence, but their current effectiveness must be tested against the exact candidate release and environment.

### 3.2 External issues to validate
- Applicable privacy, cybersecurity, consumer, employment and contractual requirements depend on actual markets, customer relationships, data-subject locations and processing roles.
- Cloud and other supplier terms, assurance reports, subprocessors, data locations and transfer mechanisms must be reviewed.
- Threats include account compromise, cross-tenant access, vulnerable dependencies, insecure changes, service disruption, data loss, supplier compromise and misuse of privileged access.
- Customer and partner expectations may impose security, availability, confidentiality, integrity and privacy commitments beyond statutory minima.

## 4. Interested parties and needs

| Interested party | Needs / expectations | Evidence required |
|---|---|---|
| Customers and business users | Confidentiality, tenant separation, availability, integrity, support and transparent privacy information | Contracts, support commitments, test evidence, notices |
| Customer personnel / data subjects | Lawful and transparent processing, rights handling, appropriate safeguards | Data maps, notices, rights workflow, processing records |
| Founder / top management | Risk visibility, accountable ownership, reliable release and incident decisions | Approved policy, risk treatment, objectives, management reviews |
| Workforce and contractors | Clear responsibilities, least privilege, training and reporting routes | Role records, access reviews, training records |
| Cloud and SaaS suppliers | Defined responsibilities, secure integration and contractual compliance | Supplier register, DPAs, assurance evidence |
| Regulators and competent authorities | Compliance with applicable law and timely cooperation | Legal register, incident and rights records |
| Independent auditors / certification body | Defined scope, objective evidence, access to records and impartial audit | Approved scope, SoA, audit programme, evidence register |

This table is an initial stakeholder analysis. Management must confirm completeness and actual obligations.

## 5. Proposed boundaries and interfaces

### 5.1 In scope
- Avenize product lifecycle and production service operations.
- Supporting engineering, security, support and governance processes.
- Information assets and systems used to build, deploy, administer, monitor and support the service.
- Workforce and contractor access to those assets.
- Suppliers and services to the extent they process Avenize information or materially support service delivery.

### 5.2 External dependencies / shared-responsibility boundaries
Cloud hosting, identity providers, payment processors, email delivery, analytics/advertising services, source hosting, monitoring and other SaaS providers may operate controls outside Avenize's direct control. Their responsibilities must be mapped rather than assumed. Supplier controls do not remove Avenize's accountability for its own configuration, access, data handling, contracts and oversight.

### 5.3 Exclusions
No exclusion is approved in this draft. Any proposed exclusion must:
1. Identify the activity, location, system or organizational unit.
2. Explain why it is outside the ISMS boundary.
3. Demonstrate that the exclusion does not impair the ISMS's ability to meet its intended outcomes or create an unaddressed interface risk.
4. Be approved by top management and recorded here with rationale.

## 6. Locations, people, systems and data — validation register

| Item | Current status | Required validation |
|---|---|---|
| Contracting and operating legal entity | Not fully documentary-verified in this ISMS record | Confirm exact registered name, legal form, registration details and contracting entity |
| Workforce / contractor locations | Unknown | List employees, contractors, support and administrative locations; include remote working |
| Hosting and data-residency regions | Unknown / not approved as scope facts | Obtain provider configuration and contractual evidence for each environment |
| Production and non-production systems | Inventory incomplete | Record system name, owner, purpose, environment, data class and access path |
| Customer and data-subject geographies | Unknown as a complete population | Derive from actual customer and service records; do not infer from marketing intent |
| Subprocessors and vendors | Register incomplete | Inventory providers, services, data access, subprocessors, locations and assurance |
| Physical premises and assets | Unknown | Determine whether any premises, endpoints or physical assets are used to process in-scope information |
| Support and incident channels | To be confirmed | Map channels, systems, owners, retention and access controls |

Unknown means unknown; it is not evidence of absence.

## 7. Risk-based scope maintenance

The scope must be reviewed:
- At least annually as part of management review.
- Before entering a materially new jurisdiction or service line.
- Before material architecture, hosting, supplier, workforce or data-processing changes.
- After significant incidents, acquisitions, reorganizations or changes in legal obligations.
- When risk assessment identifies an omitted interface or asset.

Changes require version control, impact assessment, approval and corresponding updates to the risk register, asset inventory, legal register, SoA and evidence register.

## 8. Approval and release criteria

This document becomes an approved scope only when:
- Exact legal entity and operating responsibility are verified.
- Locations, workforce, services, systems, data flows and critical suppliers are inventoried.
- Interfaces and shared-responsibility boundaries are documented.
- Exclusions (if any) have defensible rationale.
- Top management signs and dates the scope.
- The approved scope is communicated to relevant interested parties and used consistently in the risk assessment, SoA and audit programme.

**Approval record**

| Role | Name | Decision | Date |
|---|---|---|---|
| Founder / top management | Pending | Pending | Pending |
| ISMS Manager | Pending appointment | Pending | Pending |

## 9. Related documents
- GLOBAL-ASSURANCE-ROADMAP.md
- UNIFIED-CONTROL-REGISTER.md
- GLOBAL-JURISDICTION-REGISTER.md
- EVIDENCE-REGISTER.md
- ISMS-RISK-REGISTER.md

## 10. Revision history

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-26 | Initial proposed scope and context; factual validation and management approval outstanding |
