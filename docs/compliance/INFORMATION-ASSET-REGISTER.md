# Avenize Information Asset Register

**Document ID:** ISMS-AST-001  
**Version:** 0.1 (inventory template; population incomplete)  
**Status:** DRAFT — system discovery and owner validation required  
**Register owner:** ISMS Manager (appointment pending)

## 1. Purpose and rules

This register identifies information, software, infrastructure, devices, facilities and services that store, process, transmit or protect in-scope information. It is an inventory starter, not a verified configuration inventory. Entries marked "candidate" are asset classes inferred from the proposed SaaS operating model and must be matched to actual deployed systems before being treated as facts.

Do not record credentials, private keys, tokens, raw customer data or unnecessary personal data here. Store sensitive technical identifiers in an approved restricted system and reference them by controlled locator.

## 2. Asset inventory

| Asset ID | Asset / asset class | Category | Environment / location | Information handled | Business owner | Technical custodian | Criticality | Classification | Supplier / dependency | Status / evidence |
|---|---|---|---|---|---|---|---|---|---|---|
| AST-001 | Avenize SaaS application | Application / service | Production and non-production locations unknown | Customer business records, account data and service metadata — exact fields to inventory | Pending | Pending | Proposed critical | Pending classification | Hosting and application dependencies unknown | Candidate service boundary; map deployed components |
| AST-002 | Primary relational data store | Data store | Provider, project and region to verify | Tenant data, identity references, operational records — schema inventory required | Pending | Pending | Proposed critical | Confidential / personal data may be present | Database/cloud provider unknown in this register | Identify production and non-production instances; inspect schema and region |
| AST-003 | Object / file storage | Storage | Provider, buckets and region unknown | Uploaded files and generated documents, if enabled | Pending | Pending | Proposed high | Confidential / personal data may be present | Storage provider unknown | Inventory buckets, policies, retention and public-access settings |
| AST-004 | Source-code repository | Development system | Repository host and organization access to verify | Source code, configuration references, security findings; secrets must not be stored | Pending | Pending | Proposed high | Internal | Repository hosting provider | Confirm repo, branch protections, membership, audit logs and secret scanning |
| AST-005 | CI / build pipeline | Build system | Runner and artifact locations unknown | Source, build artifacts, test output, deployment metadata | Pending | Pending | Proposed high | Internal / confidential | CI provider and runner suppliers unknown | Inventory workflows, runners, permissions, artifacts and retention |
| AST-006 | Deployment platform | Hosting / runtime | Production, preview and region unknown | Application runtime data and deployment configuration | Pending | Pending | Proposed critical | Confidential | Hosting provider unknown | Inventory projects, environments, regions, domains, access and logs |
| AST-007 | Identity and authentication service | Identity service | Provider and tenant configuration unknown | Account identifiers, authentication factors and session metadata | Pending | Pending | Proposed critical | Restricted | Identity provider unknown | Map customer and workforce identity separately; inspect MFA/recovery/session controls |
| AST-008 | Payment integration | Business integration | Provider, environments and data scope unknown | Payment references and transaction status; card data handling must be established | Pending | Pending | Proposed high | Restricted | Payment provider(s) unknown | Map redirect/webhook flow; establish whether Avenize ever receives payment credentials |
| AST-009 | Email / notification service | Communications | Provider, sender domains and regions unknown | Email addresses, message content and delivery metadata | Pending | Pending | Proposed medium | Confidential | Email provider unknown | Inventory templates, logs, suppression and retention |
| AST-010 | Logging / monitoring / analytics | Observability | Providers, regions and event fields unknown | Security events, identifiers, telemetry and possibly personal data | Pending | Pending | Proposed high | Confidential / restricted | Monitoring and analytics vendors unknown | Inventory event schema, access, retention, consent and transfers |
| AST-011 | Backup and recovery assets | Resilience | Backup target, region and account unknown | Copies of production data and configuration | Pending | Pending | Proposed critical | Same as source data or stricter | Backup provider unknown | Establish coverage, encryption, retention, immutability and restore test |
| AST-012 | Workforce endpoints and admin devices | Endpoint | People and locations unknown | Source code, support access, administrative sessions | Pending | Pending | Proposed high | Confidential | Device/endpoint suppliers unknown | Inventory managed endpoints, encryption, patching, screen lock and EDR |
| AST-013 | DNS, domain and certificate management | Network / trust | Registrar, DNS provider and domains to verify | Domain routing, certificate and service identity metadata | Pending | Pending | Proposed high | Internal | DNS/registrar/certificate providers unknown | Inventory owners, MFA, DNSSEC where appropriate, change controls and expiry alerts |
| AST-014 | Customer support and case records | Business process / application | Channels, tools and locations unknown | Customer communications, attachments and account context | Pending | Pending | Proposed high | Confidential / personal data may be present | Support channel providers unknown | Map intake channels, access, escalation, retention and deletion |
| AST-015 | AI-enabled features and AI providers | Application / supplier | Feature and provider use not confirmed | Inputs, prompts, outputs and possible customer data | Pending | Pending | Proposed high if in scope | To be classified | AI providers unknown | Confirm feature inventory, data use, training terms, region, retention and human oversight |
| AST-016 | Physical facilities and removable media | Physical / endpoint | Applicability and locations unknown | Paper, devices and removable media, if used | Pending | Pending | To assess | To classify | Landlord / facility / device suppliers unknown | Determine applicability from workforce and operations inventory |

## 3. Required fields for every confirmed asset

- Unique stable ID, asset name, type, business purpose and service relationship.
- Owner, custodian, support contact and deputy.
- Environment, location/region, legal entity and supplier.
- Information categories, data subjects, classification and volume where measurable.
- Dependencies, trust boundaries, interfaces and internet exposure.
- Authentication, authorization, encryption, logging, backup and retention controls.
- Criticality, availability requirement, recovery objectives and risk references.
- Lifecycle status, last review, evidence locator and change trigger.

## 4. Reconciliation and discovery procedure

1. Export source-controlled application routes, database schemas/migrations, storage policies, edge/server functions and infrastructure configuration.
2. Reconcile code references against deployed provider projects and actual production/preview configuration using read-only evidence.
3. Inventory identity, payment, email, analytics, monitoring, DNS and backup providers from contracts/configuration—not package names alone.
4. Confirm hosting regions and data residency from provider control planes and contracts.
5. Identify owners and verify access lists.
6. Classify data and link each asset to data-flow and risk records.
7. Have owners attest completeness; have the ISMS Manager independently check high-criticality assets.
8. Review quarterly and after material architecture, vendor, data or market changes.

## 5. Approval and status

Inventory completeness: **Not established**  
Owner appointments: **Pending**  
First owner attestation: **Pending**  
Management approval: **Pending**
