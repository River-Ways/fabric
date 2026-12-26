# Avenize Supplier and Subprocessor Register

**Document ID:** VND-REG-001  
**Version:** 0.1 (inventory template; supplier population unverified)  
**Status:** DRAFT — reconcile against deployed systems, contracts and actual data flows  
**Owner:** Supplier Owner (appointment pending)

## 1. Purpose

Identify external providers that store, process, transmit, secure, monitor, support or materially enable Avenize. The register is not complete until reconciled against source code, cloud control planes, invoices, contracts, privacy notices and actual processing flows.

Do not infer that a package dependency is a supplier processing personal data. Conversely, do not omit a provider because it is accessed through an SDK, API, webhook, hosting layer, support channel or another supplier.

## 2. Supplier inventory

No provider is marked confirmed by this template. Populate each row only after verifying the current relationship.

| Supplier ID | Service category | Legal supplier / product | Service and data handled | Processing role / subprocessor | Data locations / support access | Contract / DPA | Security assurance | Criticality | Owner | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| SUP-001 | Cloud hosting / runtime / CDN | Cloudflare (referenced by source documentation); Vercel also appears in later deployment configuration history | Application runtime, network and infrastructure metadata | To assess | Unknown | Pending | Pending | Critical candidate | Unassigned | Source-level references found; current production/preview provider and contracts require verification |
| SUP-002 | Database / identity / storage | Supabase (source integration confirmed) | Customer data, account data, files, authentication and backups | To assess | Unknown | Pending | Pending | Critical candidate | Unassigned | Source evidence: `src/lib/supabase.ts` and `supabase/functions/*`; project, region, contract and deployed configuration pending |
| SUP-003 | Source hosting / CI | GitHub (repository `River-Ways/fabric`) | Source code, build artifacts, access metadata | To assess | Unknown | Pending | Pending | High candidate | Unassigned | Repository relationship confirmed; plan, org settings, region and assurance review pending |
| SUP-004 | Identity / authentication | To identify | Account identifiers, authentication and session metadata | To assess | Unknown | Pending | Pending | Critical candidate | Unassigned | Not assessed |
| SUP-005 | Payment processing | Paystack and Paddle (source integrations found) | Billing contacts, payment references, transaction status and webhook metadata | To assess separately for each provider | Unknown | Pending | Pending | High candidate | Unassigned | Code integration confirmed; which provider is live, account entities, contract terms and data regions remain unverified |
| SUP-006 | Email / communications | Resend (transactional email integration found) | Contact details, message content, delivery metadata | To assess | Unknown | Pending | Pending | Medium candidate | Unassigned | Source migration defines Resend delivery ledger; live account, region, contract and processing settings pending |
| SUP-007 | Analytics / advertising | Google Tag Manager / GA4, Microsoft Clarity and Meta Pixel (source references found) | Online identifiers, consent state and event telemetry | To assess separately per provider and tag | Unknown | Pending | Pending | High candidate | Unassigned | Source references only; actual tag configuration, activation, IDs, contracts and regions unverified |
| SUP-008 | Monitoring / logging / error reporting | Sentry (optional integration referenced) | System logs, identifiers, diagnostics and security events | To assess | Unknown | Pending | Pending | High candidate | Unassigned | Source indicates DSN-gated initialization; actual deployment activation and data settings unverified |
| SUP-009 | DNS / registrar / certificates / CDN | To identify | Domain routing, request metadata and certificate data | To assess | Unknown | Pending | Pending | High candidate | Unassigned | Not assessed |
| SUP-010 | AI / model API (if used) | To identify | Prompts, files, outputs and usage metadata | To assess | Unknown | Pending | Pending | High candidate if in scope | Unassigned | Not assessed |
| SUP-011 | Customer support / CRM | To identify | Customer correspondence, account and issue details | To assess | Unknown | Pending | Pending | Medium candidate | Unassigned | Not assessed |
| SUP-012 | Backup / disaster recovery | To identify | Replicas and copies of customer and operational data | To assess | Unknown | Pending | Pending | Critical candidate | Unassigned | Not assessed |
| SUP-013 | Security testing / independent assurance | To identify | Limited test data, reports and findings | Usually independent service provider; confirm | Unknown | Pending | Pending | High candidate | Unassigned | Not assessed |

## 3. Due diligence checklist

Before a supplier is approved for sensitive or critical use, collect and assess:
- Legal entity, service description, ownership and financial/operational dependency.
- Data categories, purposes, processing role, locations and support access.
- Complete subprocessor list and change-notification process.
- Security architecture and controls; independent assurance reports and scope/date.
- Vulnerability disclosure, penetration testing summary and remediation process.
- Encryption, key management, access control, MFA, logging and incident response.
- Backup, continuity, recovery objectives and resilience test summary.
- Breach notification commitments and cooperation obligations.
- DPA, confidentiality, audit/assurance rights, deletion/return and legal hold.
- International transfer mechanisms and supplementary measures where required.
- Retention, data export, portability, termination and secure deletion.
- Concentration risk, exit plan, portability and alternatives.

## 4. Risk tiering and review

Proposed tiers:
- **Critical:** provider failure or compromise could expose customer data, defeat tenant boundaries, disable core service or prevent recovery.
- **High:** provider handles sensitive information or materially supports security, identity, payments or operations.
- **Medium:** provider has limited data access or moderate operational impact.
- **Low:** no sensitive data and limited dependency, supported by evidence.

Review before onboarding, at least annually for critical/high providers, on material service/subprocessor/region changes, after a supplier incident and before renewal/termination. Frequency is provisional pending management approval and contractual requirements.

## 5. Approval and completeness

Supplier population completeness: **Not established**  
Due diligence approvals: **Pending**  
Owner assignments: **Pending**  
Management approval: **Pending**
