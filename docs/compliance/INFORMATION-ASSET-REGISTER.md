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
| AST-002 | Supabase project(s) and primary relational data store | Database / identity / storage platform | Source references Supabase client and Edge Functions; production project, regions and project count must be verified | Tenant data, identity references, operational records and files — exact schema required | Pending | Pending | Proposed critical | Confidential / personal data may be present | Supabase; hosting and regions unverified | Source evidence: `src/lib/supabase.ts`, `supabase/functions/*`; verify deployed project, region, RLS, storage and backup configuration |
| AST-003 | Object / file storage | Storage | Provider, buckets and region unknown | Uploaded files and generated documents, if enabled | Pending | Pending | Proposed high | Confidential / personal data may be present | Storage provider unknown | Inventory buckets, policies, retention and public-access settings |
| AST-004 | GitHub source-code repository | Development system | Repository `River-Ways/fabric`; branch/access settings require current verification | Source code, configuration references, security findings; secrets must not be stored | Pending | Pending | Proposed high | Internal | GitHub | Verify branch protections, membership, tokens/apps, audit logs and secret scanning |
| AST-005 | CI / build pipeline | Build system | Runner and artifact locations unknown | Source, build artifacts, test output, deployment metadata | Pending | Pending | Proposed high | Internal / confidential | CI provider and runner suppliers unknown | Inventory workflows, runners, permissions, artifacts and retention |
| AST-006 | Web hosting / deployment platform | Hosting / runtime | Repository cookie policy and operations docs describe Cloudflare; later deployment work also references Vercel. Authoritative current production/preview routing must be reconciled | Application runtime data and deployment configuration | Pending | Pending | Proposed critical | Confidential | Cloudflare and/or Vercel relationship requires environment-level verification | Inspect current production and preview projects, DNS, build triggers, regions, access and logs; do not infer from old docs |
| AST-007 | Identity and authentication service | Identity service | Provider and tenant configuration unknown | Account identifiers, authentication factors and session metadata | Pending | Pending | Proposed critical | Restricted | Identity provider unknown | Map customer and workforce identity separately; inspect MFA/recovery/session controls |
| AST-008 | Payment integrations | Business integration | Source contains Paystack and Paddle checkout/verification/webhook functions; enabled provider(s) and environments unverified | Billing contacts, payment references, transaction status and webhook metadata; card-data boundary must be established | Pending | Pending | Proposed high | Restricted | Paystack and Paddle code integrations; live contract/configuration unverified | Map each provider's actual enabled flow; establish whether Avenize ever receives payment credentials; verify signature, idempotency and data retention |
| AST-009 | Resend transactional email integration | Communications | Source migration defines Resend-backed transactional email ledger; actual provider account, regions and sending status unverified | Recipient addresses, message metadata, template and delivery events | Pending | Pending | Proposed medium | Confidential | Resend; verify account and contract | Review `supabase/migrations/20260822170000_resend_email_subsystem.sql`; inventory templates, webhook, logs, suppression and retention |
| AST-010 | Analytics, advertising and error monitoring | Observability / tracking | Source references GA4, Google Tag Manager, Microsoft Clarity, Meta Pixel and optional Sentry; runtime activation and IDs unverified | Consent state, online identifiers, event metadata, diagnostics and security events | Pending | Pending | Proposed high | Confidential / restricted | Google, Microsoft, Meta and Sentry integrations referenced; contracts/regions unverified | Reconcile `src/lib/ga4.ts`, `src/lib/metaPixel.ts`, `src/lib/sentry.ts`, `src/pages/CookiePolicy.tsx` and tag configuration; verify consent, event fields, access, retention and transfers |
| AST-011 | Backup and recovery assets | Resilience | Backup target, region and account unknown | Copies of production data and configuration | Pending | Pending | Proposed critical | Same as source data or stricter | Backup provider unknown | Establish coverage, encryption, retention, immutability and restore test |
| AST-012 | Workforce endpoints and admin devices | Endpoint | People and locations unknown | Source code, support access, administrative sessions | Pending | Pending | Proposed high | Confidential | Device/endpoint suppliers unknown | Inventory managed endpoints, encryption, patching, screen lock and EDR |
| AST-013 | DNS, domain, CDN and certificate management | Network / trust | Cookie policy and release documentation reference Cloudflare; current authoritative DNS/CDN and Vercel relationship to verify | Domain routing, request metadata, certificate and service identity metadata | Pending | Pending | Proposed high | Internal | Cloudflare and/or other providers to verify | Inventory zones, registrar, DNS records, CDN, certificate lifecycle, owners, MFA and change controls |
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
