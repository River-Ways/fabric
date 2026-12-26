# Avenize Data-Flow and Processing Inventory

**Document ID:** PRIV-DATA-001  
**Version:** 0.1 (initial template and candidate flows)  
**Status:** DRAFT — actual data fields, purposes, roles, locations and legal bases require validation  
**Owner:** Privacy / Legal Owner (appointment pending)

## 1. Purpose

This inventory records how information and personal data enter, move through, are accessed by, disclosed from, retained in and deleted from Avenize systems. It is an initial process map, not a completed record of processing activities (ROPA), data-protection impact assessment or legal conclusion.

Candidate flows below describe common SaaS functions to investigate. They must not be treated as confirmation that a feature is live or that a particular data field is collected.

## 2. Candidate processing-flow register

| Flow ID | Business process | Data subjects / sources | Candidate data categories (verify exact fields) | Purpose (validate) | Systems / recipients | Locations / transfers | Provisional role analysis | Retention / deletion | Legal basis / notice | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| FLOW-001 | Account registration and authentication | Customer owner, invited users; directly supplied | Name, email, credentials/auth factors, session/security metadata | Create and secure accounts | App, Supabase Auth integration, email service | Supabase project/region and email delivery location unverified | Avenize may be controller for account administration; customer role for workforce records must be assessed | Schedule not approved | Counsel review by purpose and jurisdiction | Source reference: `src/lib/supabase.ts`; runtime settings and deployed project unverified |
| FLOW-002 | Customer business operations | Customer business owners, staff, clients, suppliers | Business records and any personal data entered by customers; exact schema required | Provide business-management functions | App, database, storage, backups, support | Unknown | Avenize may act as processor for customer-directed data; separate controller purposes must be identified | Schedule not approved | DPA, customer instructions and applicable law | Not assessed |
| FLOW-003 | Invitations and workforce access | Inviter and invitee | Email, role, invitation token metadata, audit events | Grant authorized workspace access | App, identity, email | Unknown | Role depends on purpose and customer relationship | Schedule not approved | Contract / lawful basis review | Not assessed |
| FLOW-004 | Customer support and service communications | Customer users and support personnel | Contact details, correspondence, attachments, diagnostic data | Resolve requests and maintain service | Support channel, app, email, logs | Unknown | Controller/processor split must be assessed per case | Schedule not approved | Notice, contract and legal review | Not assessed |
| FLOW-005 | Billing and payment events | Account owner, payer, billing contact | Invoice/contact data, payment reference, status, webhook metadata; card-data boundary unknown | Collect subscription payment and reconcile entitlement | App, Paystack and Paddle code paths, Supabase database/webhooks | Provider and Supabase regions unknown | Avenize likely controller for its own billing records; provider role depends on contract | Schedule not approved | Contract, accounting and payment law review | Source references: `supabase/functions/paystack-webhook/index.ts`, `supabase/functions/paddle-checkout/index.ts`; enabled provider and production use unverified |
| FLOW-006 | Product analytics and advertising measurement | Website visitors and users | Consent state, online identifiers, event metadata, pixel/analytics events | Product measurement / marketing attribution if enabled | Browser, Google Tag Manager / GA4, Microsoft Clarity and Meta Pixel integrations | Unknown | Controller and vendor roles must be assessed; consent/ePrivacy requirements may apply | Schedule not approved | Consent and lawful-basis analysis required | Source references: `src/lib/metaPixel.ts`, `src/lib/ga4.ts`, `src/pages/CookiePolicy.tsx`; live tags and runtime behavior unverified |
| FLOW-007 | Security monitoring and incident response | Customers, workforce and visitors whose activity is logged | IP/device/session metadata, security events, identifiers, incident reports | Protect service, investigate misuse and meet obligations | App logs, optional Sentry integration, cloud provider, incident records | Unknown | Avenize controller for security operations in many contexts; validate | Schedule not approved | Legitimate interest / legal obligation analysis by counsel | Source reference: `src/lib/sentry.ts`; DSN-gated deployment activation and event scrubbing unverified |
| FLOW-008 | Privacy rights requests | Data subjects, customer contacts | Identity verification, request details, response and action log | Fulfil applicable rights and demonstrate response | Support, app, database, vendors and backups | Unknown | Depends on whether Avenize is controller or processor for the data | Schedule not approved | Applicable privacy law and contract | Not assessed |
| FLOW-009 | Backup, restoration and disaster recovery | Data subjects represented in backed-up records | Copies of in-scope source data and configuration | Restore service and preserve availability/integrity | Backup platform, cloud storage, recovery environment | Unknown | Same role as source processing, subject to provider roles | Expiry/deletion propagation not defined | Contract and legal review | Not assessed |
| FLOW-010 | AI-assisted functionality (if enabled) | Users and people described in submitted content | Prompts, uploaded content, outputs and usage metadata | Feature-specific purpose not yet established | Avenize feature, model/API provider, logs | Unknown | Must be assessed per feature/provider; do not assume processor-only role | Unknown | DPIA, notice, contract and transfer review as triggered | Not assessed |

## 3. Required processing record

For each confirmed activity record:
- Business process, purpose, owner and system/asset IDs.
- Data subjects, categories, source, collection method and whether required/optional.
- Controller, processor, joint-controller and subprocessor roles with rationale.
- Recipients, vendors, subprocessors, countries and remote support access.
- Lawful basis and additional condition where required; purpose compatibility.
- Privacy notice version and collection point.
- Consent or preference state where required, including withdrawal behavior.
- Retention period, deletion trigger, legal holds, backup expiry and vendor deletion.
- Security measures, access controls, encryption and logging.
- Transfer mechanism and assessment where required.
- DPIA screening outcome and approval where applicable.
- Data subject rights route and processor-assistance procedure.
- Evidence locator, reviewer, last review and change trigger.

## 4. Data-flow mapping requirements

Create a diagram for each material process showing:
1. Source / data subject.
2. Collection interface and notice.
3. Application/API boundary and authentication.
4. Database, object storage, cache, search and logs.
5. Internal users and privileged access paths.
6. Third-party recipients and subprocessors.
7. Backups, replicas, exports and support tooling.
8. Retention, deletion, legal hold and exit paths.
9. Country/region for every processing and access location.

Mark trust boundaries, encryption in transit/at rest, tenant identifiers, authorization enforcement and any cross-border movement. Validate diagrams against code, provider configuration and contracts.

## 5. Validation gates

- No flow is marked complete without actual schema/configuration/contract evidence.
- No legal basis or controller/processor role is approved by engineering inference; qualified privacy counsel must validate material interpretations.
- No provider is omitted because it is only used through a library, SDK, webhook, support channel or subprocessor.
- No deletion claim is made until primary systems, object stores, logs, exports, backups and vendor copies are addressed.
- Use synthetic records for test cases and redact evidence.

## 6. Approval

Inventory completeness: **Not established**  
Privacy/legal review: **Pending**  
Management approval: **Pending**
