# Avenize Infrastructure 2030 — staged implementation roadmap

**Status:** Proposed implementation contract  
**Stages:** Onboarding → Pre-Ads → Post-Ads  
**Operating principle:** Build the minimum complete, safe foundation needed for the next customer milestone; do not defer baseline security, privacy, accessibility or data integrity.

## Purpose

This roadmap divides the shared infrastructure programme into three cumulative delivery stages aligned to Avenize's commercial journey:

1. **Onboarding:** safely acquire, register, configure, serve and retain the first real customers.
2. **Pre-Ads:** harden the complete customer and measurement journey before increasing paid or broad public acquisition.
3. **Post-Ads:** compound product differentiation through governed intelligence, adaptive workflows, relationships and ecosystem capabilities.

The stages are not permission to ship insecure foundations. Each stage inherits all previously accepted controls.

## Stage 1 — Onboarding: first real customers

### Objective

A real business can discover Avenize, register, verify its identity, create a workspace, invite its team, complete a meaningful business workflow, receive required communications and obtain help when something fails.

### Workstreams and deliverables

| Workstream | Required deliverables |
|---|---|
| Identity and account lifecycle | Signup, login, email verification, password recovery, session lifecycle, secure account notices and optional stronger authentication paths. |
| Tenant and authorization boundaries | Workspace isolation, role/permission enforcement, least privilege, server-side authorization and explicit denial behaviour. |
| Privacy and consent baseline | Clear purposes, data minimisation, consent/preferences where required, retention/deletion design and safe handling of personal/business data. |
| Customer onboarding | Business profile, workspace setup, guided first-run experience, contextual help, progressive disclosure and a clear first-value path. |
| Team lifecycle | Invitations, membership changes, role assignment, revocation and auditable access changes. |
| Transactional communications | Verification, welcome, invitation, security and essential account/billing notices; delivery status, retries, bounce handling and opt-out rules where applicable. |
| Operational reliability | Durable event processing, idempotency, bounded retries, dead-letter/recovery handling, error reporting, support escalation and audit events. |
| Data integrity and provenance | Source references for business facts, explicit unknown/unverified states, currency-aware amounts, exportability and no synthetic customer records. |
| Human relationship foundation | Promise Keeper, relationship-care states, Avenize Moments projection and consent-aware recognition foundations. No unsolicited automatic outreach. |
| Launch experience | Responsive onboarding and account surfaces, accessible forms and errors, coherent Avenize branding, user appearance preferences and workspace identity. |

### Exit gate — onboarding complete

- A real customer completes signup, verification, workspace creation and first meaningful workflow.
- A second user can be invited, assigned an appropriate role and later revoked.
- Cross-tenant access attempts are denied and tested.
- Required transactional messages have observable delivery/retry/failure states.
- Critical user actions are auditable and recoverable.
- The experience is usable on mobile and desktop and has passed accessibility checks on critical paths.
- No fake business activity, revenue, recognition or customer outcomes are presented as real.
- Environment-specific controls that require external credentials are explicitly marked blocked until the owner supplies them; code readiness is not represented as live verification.

## Stage 2 — Pre-Ads: public exposure and acquisition readiness

### Objective

Avenize can withstand increased exposure, protect users and business data, measure acquisition accurately and prove payment and conversion journeys before scaling paid acquisition.

### Workstreams and deliverables

| Workstream | Required deliverables |
|---|---|
| Security hardening | Threat models, dependency and software supply-chain controls, secrets/key lifecycle, abuse controls, rate limits, security monitoring and incident response. |
| Identity hardening | Strong authentication options, suspicious-session/risk controls, service identities and safe delegated authorization. |
| Privacy and consent enforcement | Consent lifecycle, analytics/marketing preferences, purpose enforcement, retention/deletion workflows and consent-aware tags. |
| Ads measurement | Verified marketing and app analytics streams, Google tag/GA4, approved Meta measurement/CAPI integration, conversion deduplication and attribution quality. |
| Payment integrity | Idempotent webhook handling, payment/subscription lifecycle, reconciliation, revenue attribution, audit trails and failure recovery. |
| Resilience and recovery | Backups, restore rehearsal, operational monitoring, incident runbooks, graceful degradation and dependency failure handling. |
| AI/automation safety baseline | Distinct agent/service identities, scoped tools, least privilege, execution limits, approval boundaries, logs and human escalation. |
| Public journey quality | Marketing-to-app continuity, clear pricing/trust information, signup conversion, performance, accessibility, responsive behaviour and consistent design system. |

### Exit gate — pre-Ads complete

- All release-critical Ads Gate checks pass with evidence.
- Marketing and app analytics are independently verified; consent state is respected.
- Conversion and payment events are deduplicated and reconciled against their canonical sources.
- Payment lifecycle and revenue attribution are proven in an approved test environment.
- Security monitoring, abuse controls, backup/restore and incident procedures are exercised.
- Critical customer journeys pass mobile and desktop verification.
- External blockers are named with owner, evidence required and explicit status; no blocked item is silently counted as passed.
- Production configuration, deployment, live payment and external vendor changes require the owner's explicit approval.

## Stage 3 — Post-Ads: differentiation and compounding intelligence

### Objective

Evolve Avenize into an adaptive, relational business operating system while retaining transparent controls, portability and customer trust.

### Workstreams and deliverables

| Workstream | Required deliverables |
|---|---|
| Business Wrapped and intelligence | Weekly, monthly, quarterly and yearly summaries, streaks, milestones, trends and explainable insights grounded in source events and coverage metadata. |
| Relationship intelligence | Star client, loyal/rising/comeback recognition, Twilight client-care state, partner/employee recognition and respectful lifecycle support. |
| Governed AI workforce | Agent orchestration, role-scoped tools, task delegation, approval checkpoints, execution budgets, evaluation and auditability. |
| Context and institutional memory | Business/workspace context, workflow history and preferences with provenance, correction, access control, expiry and deletion. |
| Adaptive experience | Role-, responsibility-, entitlement- and workflow-aware navigation; accessible personalisation; user appearance and workspace branding controls. |
| Offline and low-connectivity support | Resilient drafts, offline-aware workflows, safe synchronisation, conflict resolution and low-bandwidth operation. |
| Interoperability and portability | Stable APIs, webhooks, integration contracts, import/export, provider fallback and reduced vendor lock-in. |
| Continuity and governance | Business succession/handover, financial continuity, regulatory adaptability, explainable/contestable decisions and lifecycle governance. |
| Cost and resource governance | AI/tool budgets, usage limits, resource visibility, provider fallback and graceful degradation. |

### Exit gate — post-Ads capabilities complete

- All intelligence is source-backed, explainable and clearly labels missing or incomplete coverage.
- Recognition and relationship signals use transparent criteria, respect privacy and require appropriate consent before sharing.
- Agents have distinct identities, bounded permissions and auditable execution; consequential actions have appropriate human approval.
- Customers can access and export their data through documented interfaces.
- Offline synchronisation and recovery do not silently overwrite or duplicate business records.
- Adaptive interfaces preserve discoverability, accessibility and access to all authorised capabilities.
- AI is optional where deterministic workflows are sufficient.

## Cross-stage non-negotiable architecture rules

1. **One canonical source of truth:** projections such as Moments and Wrapped must not create a competing event or financial ledger.
2. **Tenant isolation by design:** every data access and background task is scoped to the owning workspace and authorised actor.
3. **Least privilege:** users, services and agents receive only the permissions needed for the specific task.
4. **Evidence before claims:** metrics, recognition, payments and operational status must carry source/provenance and coverage semantics.
5. **Human agency:** no consequential external action or intrusive outreach solely because an AI inferred it would be useful.
6. **Privacy by default:** collect only what is needed; make visibility, consent, retention and deletion understandable.
7. **Failure is a state:** retries, unknowns, blocked dependencies and incomplete data must be visible and recoverable.
8. **Accessible by default:** keyboard, screen-reader, responsive and low-bandwidth considerations are part of acceptance, not polish.
9. **No production side effects without approval:** no production configuration, deployment, merge, migration, live payment or external communication without explicit owner approval.
10. **No fake proof:** never substitute synthetic customer activity or fabricated success metrics for real evidence.

## Delivery and verification protocol

For every workstream use:

**FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**

Each work item must record:
- implementation owner and affected modules;
- dependencies and external credentials, if any;
- code change and tests added;
- test/typecheck/build/CI evidence actually observed;
- security, privacy, accessibility and tenant-isolation impact;
- unresolved blockers and exact evidence needed to clear them;
- production approval requirement, if applicable.

Do not report a workstream as complete because documentation exists, a PR was opened, or an agent says it is ready. Distinguish **implemented**, **tests passed**, **independently validated**, **environment verified** and **production approved**.

## Dependency and sequencing rules

- Onboarding identity, tenant isolation, privacy, communications and data integrity are prerequisites for real customer onboarding.
- Pre-Ads builds on onboarding and adds public-exposure hardening, verified measurement, payment attribution and recovery.
- Post-Ads builds on trustworthy event, identity, permission and audit foundations.
- Supabase schema/RLS and live integration verification remain environment-dependent and must wait for the required project details and explicit authorization. Do not fabricate credentials or substitute production writes.
- Ads Gate must not block unrelated safe onboarding work.
- Branding and launch-surface design quality are included in both onboarding and pre-Ads acceptance; they are not deferred to post-Ads.


## Cross-industry capabilities to bring into Avenize

These patterns are adapted from other software categories. They are product opportunities, not claims that Avenize already implements them. Prioritise reusable capabilities that fit service businesses before adding specialist industry modules.

### 1. Healthcare and safety-critical operations → controlled handoffs and evidence

- **Structured handoff records:** outgoing owner, incoming owner, current state, open risks, next action and acknowledgement.
- **Checklists and protocol templates:** repeatable quality/safety procedures with versioning, completion evidence and exceptions.
- **Incident and near-miss management:** report, classify, investigate, assign corrective action, verify closure and learn from recurring patterns.
- **Consent and access receipts:** record who authorised a sensitive action, for what purpose, when and within what scope.
- **Applicability:** onboarding, projects, tickets, People, Security, Knowledge and customer delivery. Do not turn Avenize into a clinical record system without a separate regulated product and compliance programme.

### 2. Aviation and emergency management → operational control and continuity

- **Business control tower:** a role-aware view of critical exceptions, overdue promises, blocked work, cash exposure, service delivery risk and decisions requiring attention.
- **Runbooks and emergency modes:** clear roles, escalation contacts, approved steps, communications and return-to-normal checklists.
- **Dependency maps:** show which customers, jobs, suppliers, services and systems are affected by a disruption.
- **Continuity rehearsal:** scheduled tabletop exercises for account compromise, payment outage, staff absence, data recovery and supplier failure.
- **Applicability:** onboarding foundation for escalation/audit; pre-Ads incident and restore readiness; post-Ads dependency-aware recommendations.

### 3. Logistics and supply chain → traceability and exception management

- **Order/job trace:** a durable timeline from request → quote → approval → scheduling → fulfilment → proof of delivery/completion → invoice → payment.
- **Chain of custody:** who received, transferred, changed or approved an item, document, asset or job state.
- **Proof of work:** timestamped, permission-controlled photos, files, customer sign-off and completion notes.
- **Exception queue:** late, missing, damaged, disputed, blocked or partially completed work with an owner and resolution SLA.
- **Supplier performance:** delivery reliability, quality issues, lead times and dispute history, based on verified records.
- **Applicability:** Projects, Inventory, Tickets, CRM, Finance and customer/partner portals.

### 4. Construction and field service → job costing and change control

- **Quote-to-cash job lifecycle:** estimates, scopes, versions, approvals, deposits, work orders, labour/material costs, variations, completion and final collection.
- **Change orders:** capture scope changes, reason, customer approval, price and schedule impact before work proceeds.
- **Job costing:** compare estimated versus actual labour, materials, travel, subcontractor and overhead costs.
- **Field execution:** mobile work orders, dispatch, technician schedules, checklists, photos, customer sign-off and offline capture.
- **Asset/service history:** equipment register, warranty, maintenance plan, service visits and parts used.
- **Applicability:** make these configurable service-business capabilities, then package vertical-specific workflows for trades, maintenance, agencies and professional services.

### 5. Banking and fintech → financial control, not just payment collection

- **Cash position:** expected inflows/outflows, receivables ageing, payables, committed spend and near-term liquidity forecast.
- **Reconciliation workbench:** match bank/payment-provider events to invoices, orders, fees, refunds and ledger entries; surface unmatched items rather than silently guessing.
- **Approval matrix:** maker-checker approvals, spend thresholds, separation of duties and immutable approval history.
- **Financial close checklist:** period tasks, missing evidence, unresolved reconciliation items and owner sign-off.
- **Collections intelligence:** respectful reminders, dispute states, promised payment dates and escalation rules.
- **Applicability:** Finance/Accounting and business control tower. Do not custody funds, lend, issue cards or provide regulated financial services without a separate legal, risk and partner strategy.

### 6. Legal and contract lifecycle → commitments and controlled documents

- **Contract/work-order repository:** versioned agreements, scope, parties, dates, renewal and termination terms.
- **Obligation register:** promises, deliverables, approvals, payment milestones and renewal deadlines extracted or entered with human verification.
- **Approval and signature workflow:** authorised reviewers, version lock, decision record and evidence of acceptance.
- **Dispute case file:** linked communications, invoices, work evidence, decisions and resolution timeline.
- **Applicability:** CRM, Projects, Tickets, Knowledge and Promise Keeper. Electronic signature provider integration can be an optional adapter.

### 7. Hospitality and commerce → customer experience and loyalty

- **Customer preference and service context:** consented preferences, accessibility requests, communication preferences and relevant interaction history.
- **Service recovery:** complaint acknowledgement, ownership, resolution target, compensation approval and follow-up.
- **Membership/loyalty rules:** transparent earned benefits, expiry and redemption; no opaque scoring or manipulative engagement.
- **Customer self-service:** booking/request, quote approval, status tracking, document access, payment and feedback.
- **Applicability:** CRM, Portal, Campaigns, Tickets, Calendar and the human relationship layer.

### 8. DevOps and cybersecurity → change, reliability and observability

- **Change management:** proposed change, risk, approver, rollout, verification, rollback plan and post-change review.
- **Service objectives:** availability and latency objectives for critical customer journeys, not just infrastructure uptime.
- **Error budgets and release gates:** release decisions informed by customer impact and reliability evidence.
- **Data lineage:** trace a displayed metric or recommendation to source records, transformations, freshness and coverage.
- **Security case management:** finding, severity, affected asset/tenant, owner, remediation, exception expiry and verification.
- **Applicability:** shared platform, Security, Reports, Automations and engineering operations.

## Additional platform capabilities missing from the original stage lists

The following should become explicit workstreams rather than remain implied:

| Capability | Stage | Why it matters | Minimum deliverable |
|---|---|---|---|
| Configurable workflow/state engine | Onboarding foundation; expand pre-Ads | Prevents each module from inventing incompatible statuses and automation semantics | Versioned state transitions, guards, actor permissions, audit events and safe retries |
| Universal approvals and separation of duties | Onboarding baseline; harden pre-Ads | Prevents one person or agent from silently performing every consequential step | Reusable approval policies, thresholds, delegation, expiry and immutable decision trail |
| Exception and escalation management | Onboarding | Businesses operate through exceptions, not only happy paths | Shared queue with owner, severity, due time, SLA, escalation and resolution evidence |
| Customer, supplier and partner portals | Onboarding minimum customer portal; expand post-Ads | Extends workflows beyond employees and creates network value | Scoped external identities, least-privilege views, requests, approvals, documents and status |
| Data import and migration toolkit | Onboarding | Switching cost and setup effort are major adoption barriers | Validated CSV import, mapping, preview, deduplication, error report, rollback and provenance |
| Document and evidence management | Onboarding | Work, contracts, invoices and approvals need a reliable evidence trail | Versioning, permissions, retention, links to canonical records and export |
| Service catalogue and quoting | Onboarding for target service workflows | Connects demand to deliverable work and revenue | Configurable services, price/estimate versions, quote approval and conversion to work order |
| Scheduling, capacity and dispatch | Onboarding for service-business beachhead | Converts a sale into a deliverable commitment | Availability, skills, location/travel buffers, assignment, rescheduling and customer notification |
| Job profitability and margin intelligence | Pre-Ads foundation; expand post-Ads | Revenue alone does not show whether a job or customer is profitable | Estimated vs actual cost, contribution margin, variance reasons and confidence/coverage |
| Business continuity and succession | Post-Ads | Small businesses are vulnerable to owner absence and key-person dependency | Delegated authority, critical process register, emergency contacts and handover package |
| Product and workflow analytics | Pre-Ads | Reveals where customers fail to reach value and where work gets stuck | Funnel and workflow completion metrics with privacy controls and source definitions |
| Vertical capability packs | Post-Ads after beachhead proof | Allows industry depth without fragmenting the shared platform | Configurable templates for roles, workflows, forms, KPIs, checklists and terminology |

## Strategic product architecture: core platform plus vertical packs

Do not build a separate application for every industry, and do not force every business into one generic workflow.

Build:
1. **Shared core:** identity, tenant boundaries, records, workflow engine, permissions, approvals, events, documents, notifications, audit, analytics and integrations.
2. **Service-business operating layer:** leads, customers, service catalogue, quotes, jobs, scheduling, delivery evidence, invoices, collections, suppliers and customer portal.
3. **Vertical packs:** configurable workflow templates, role presets, forms, terminology, KPIs, checklists and compliance requirements for specific niches.
4. **Extension ecosystem:** documented APIs, webhooks, import/export and partner integrations.

Initial packs to validate with real customers:
- Home and field services (repairs, maintenance, installation and trades).
- Agencies and professional services (scopes, retainers, projects, approvals and billable time).
- Business support providers (recurring service plans, tickets, SLAs and renewals).
- Retail/service hybrids (appointments, inventory, POS/payment and customer loyalty).

Do not build all four packs at once. Choose the first beachhead from observed customer workflow frequency, willingness to pay, operational pain and data gravity.

## Differentiation and defensibility

Avenize's defensibility should compound through:
- **Workflow gravity:** the customer runs recurring critical operations in Avenize.
- **Data gravity:** business records, relationships, commitments and evidence are connected and portable.
- **Outcome intelligence:** the system can explain what improved, what is stuck, what is at risk and why.
- **Network value:** customers, employees, suppliers and partners can collaborate through permissioned workflows.
- **Trust:** every important action is attributable, reversible where possible, explainable and governed.
- **Vertical depth:** industry packs reflect real operational practices rather than generic labels.
- **Switching value without lock-in:** customers stay because Avenize helps them operate better, not because their data is trapped.

## Prioritisation rule

Score each candidate capability against:
1. Frequency of the problem in the target customer segment.
2. Financial or operational impact.
3. How often the workflow occurs in Avenize.
4. Whether it creates reusable platform leverage.
5. Evidence from real customer discovery and usage.
6. Implementation and support burden.
7. Security, privacy and regulatory risk.

Build high-frequency, high-impact shared capabilities before low-frequency specialist features. Treat customer interviews and observed onboarding as evidence, not as a reason to postpone obvious safety and reliability foundations.


## Current implementation context

The human-business-layer foundation is tracked separately in [PR #920](https://github.com/River-Ways/fabric/pull/920). It adds deterministic contracts for Wrapped periods, relationship states, operating-calendar streaks, recognition eligibility, Promise Keeper and Moments projections. That PR is a foundation slice, not completion of the three stages; tests and local typecheck still require execution.

This roadmap is an implementation contract and sequencing guide. It does not claim that any stage has passed its exit gate.
