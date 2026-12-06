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

## Current implementation context

The human-business-layer foundation is tracked separately in [PR #920](https://github.com/River-Ways/fabric/pull/920). It adds deterministic contracts for Wrapped periods, relationship states, operating-calendar streaks, recognition eligibility, Promise Keeper and Moments projections. That PR is a foundation slice, not completion of the three stages; tests and local typecheck still require execution.

This roadmap is an implementation contract and sequencing guide. It does not claim that any stage has passed its exit gate.
