# Avenize Complete Product and Application Architecture — Three-Stage Delivery Plan

**Date:** 2026-12-13  
**Repository:** River-Ways/fabric  
**Planning branch:** feat/b2b-visibility-discovery-priorities-20261213  
**Baseline:** main at ee853666ec98fde08273db0f83dad35f6829b227  
**Status:** Governing implementation plan; requirements still require source/test/production reconciliation.

## Product destination

Avenize is a global, adaptive Business Operating, Intelligence, Improvement and Growth Platform. It must make business easy to manage and understand, provide the state of a business in seconds, turn intentions into measurable outcomes, and connect operations, professional expertise, business discovery, commerce and growth in one coherent environment.

Avenize is not a disconnected collection of CRM/ERP modules, nor just an advertising platform. It combines:
- Run the business: people, customers, finance, operations, projects, knowledge, productivity and governance.
- Understand the business: Business Brain, Business Graph, real-time state, intelligence, risks, opportunities and forecasts.
- Improve the business: audits, playbooks, recommendations, assigned actions and measured reassessment.
- Grow the business: marketing, B2B visibility, business discovery, partnerships, campaigns, marketplace and commerce.

The three delivery stages are:
1. **Onboarding / Customer One Readiness** — safe, useful, integrated product and reliable foundations.
2. **Avenize Ads Gate / Acquisition Readiness** — certify Avenize's own acquisition and release controls; prepare growth foundations.
3. **Post-Ads Gate / Ecosystem Expansion** — deliver the B2B Business Visibility & Discovery Network, marketplace, commerce and industry-native scale.

The Ads Gate is not the customer advertising product. The customer product is primarily B2B: businesses showcasing what they do, finding other businesses, suppliers and professional services, promoting offers and generating qualified commercial opportunities. External publisher/AdSense-like monetisation is not part of the current requirement.

## Non-negotiable implementation governance

- One authority: this plan plus the Master Requirements & Implementation Register; workstream plans and PRs inherit from it.
- Work from the connected repository `River-Ways/fabric`; verify current main/branch/PR state before each work batch.
- No fake/demo customer data, invented verification, or claims of deployment from source changes.
- No production deployment, routing changes, production migrations, payment actions, secrets, live feature flags or customer-data writes without explicit approval.
- Preserve tenant isolation, RLS, least privilege, privacy and existing working functionality.
- Build on existing canonical entities and integrations; do not duplicate modules or business identities.
- Complete related code in batches, then test and deploy once after certification rather than deploying each small change.
- Every requirement gets a unique ID, owner/workstream, dependencies, acceptance criteria, tests/evidence, risk, status and exact commit.
- Status vocabulary: Not assessed; Not started; In progress; Implemented; Test passed; Independently verified; Certified; Deployed; Production verified; Blocked; Broken; Deferred.
- Execution loop: FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE.
- If CI is unavailable, use a trustworthy alternate verification path and record the limitation. Never relabel infrastructure failure as a code pass.

## Architecture completion map — what must exist across the whole building

### A. Platform foundation and runtime
- Modular domain boundaries, shared service contracts, API conventions/versioning, typed schemas and event contracts.
- Multi-tenant workspace/business identity, organisation hierarchy, multiple businesses, branches/locations and cross-business access with explicit grants.
- Identity, authentication, invitations, sessions, MFA/SSO where enabled, account recovery and secure lifecycle.
- Role-based and fine-grained permissions across workspace, department, record, field, action and delegated access.
- RLS and server-side authorization, tenant isolation, audit trails, privacy and data retention.
- Feature flags, entitlements, plans, billing boundaries and regional availability.
- Background jobs, queues, retries, idempotency, scheduled work, event delivery and dead-letter/recovery.
- File/object storage, malware checks, signed access, previews, versioning, retention and backups.
- Observability: logs, metrics, traces, error events, alerts, SLOs and customer-safe status.
- Database migrations, schema/contract drift, backup/restore, PITR, RPO/RTO, capacity and disaster recovery.
- Caching, performance, rate limits, abuse prevention, API reliability and graceful degradation.
- Environment separation, secrets management, controlled releases, rollback and deployment evidence.

### B. Shared business operating layer
- Canonical business, person, team, customer, supplier, product, service, transaction, project, asset, process, document, goal and outcome records.
- Global search, command/action surface, notifications, calendar, tasks, approvals, files, forms, reporting and audit.
- Unified activity timeline and relationship graph.
- Workflow engine with triggers, conditions, approvals, assignments, escalation, retries, recovery and audit.
- Import/export, integrations, webhooks, API access and external identity mapping.
- Offline-first capability where workflows require it: local persistence, queueing, conflict resolution, idempotent sync, stale-state warnings, retry and recovery.
- Globalisation: locale, language, currency, time zone, units, country-specific tax/compliance configuration and regional workflows.
- Responsive mobile-first UX, accessibility, keyboard support, low-bandwidth behaviour and installable web experience.

### C. Business operating domains
1. CRM, customer lifecycle, sales, pipeline, quotes, proposals, orders, support and retention.
2. Finance, accounting, cash flow, AP/AR, expenses, invoicing, payments, reconciliation, budgets and profitability.
3. People and HR: workforce plans, recruitment, CV evidence review, structured interviews, reference management, onboarding, employee records, attendance, leave, payroll integration, appraisals, development, grievances, offboarding and asset/access return.
4. Operations: inventory, stock, procurement, supplier management, warehouses, assets, maintenance, vehicles/mileage/fuel, logistics, fulfilment, service operations and quality.
5. Projects, tasks, portfolio, resources, calendars, workload, collaboration, tickets and service delivery.
6. Knowledge, documents, SOPs, policies, procedures, protocols, checklists, version control, acknowledgements and process discovery.
7. Unified productivity: documents, spreadsheets, presentations, file management, templates, collaborative editing, comments, version history, import/export and permissions.
8. Marketing, brand, content, communications, campaign planning, customer experience, social channels, analytics and conversion optimisation.
9. Industry-native vertical capabilities: industry/sub-industry/business-model workflows, terminology, data models, controls, KPIs, templates and benchmarks.

### D. Intelligence and improvement layer
- Business Graph linking business entities and events.
- Business Brain for contextual, permission-aware understanding.
- Need Engine to infer appropriate business workflows and recommend capabilities based on declared context and observed permitted signals.
- State of Business in Seconds: finance, customers, sales, workforce, operations, marketing, risk, capacity and goals.
- Intent-to-Outcome engine: objective → analysis → plan → budget → project/tasks → owners → deadlines → approvals → execution → evidence → measured result.
- Continuous Business Audit: operational, financial, commercial, people, security and process controls; evidence-backed findings and corrective actions.
- Revenue leakage, margin, pricing, offer, cash-flow, inventory, customer, workforce and process analysis.
- Forecasts and recommendations with explanation, confidence and source provenance.
- 30/60/90-day re-assessment and weekly/monthly/quarterly/yearly business stories.
- Business Playbooks connected to real data, workflows, owners, tasks and outcome measurement.
- Sarah as role-aware companion/orchestrator; respects permissions, approvals, tenant boundaries, user intent and human review. No autonomous destructive or production actions.

### E. Growth and B2B ecosystem
- Public business showcase with owner-selected fields and private-by-default drafts.
- Products, services, capabilities, credentials, case studies and service geographies.
- B2B directory/search/discovery, need-based matching, supplier and professional discovery.
- Business promotion campaigns and clearly labelled sponsored placements.
- Enquiries, introductions, RFQs, quotes, bookings, contracts, orders and CRM handoff.
- Marketplace seller/provider onboarding, verification, moderation, catalogues, fulfilment, payments, refunds, disputes and reviews.
- Partner/consultant/agency multi-client workspace, referral attribution, co-branded reports, certification and revenue share.
- Meta, X and LinkedIn adapters only within supported APIs, permissions and platform policies.
- Outcome measurement: qualified leads, quote rates, conversion, revenue, margin, repeat business and channel profitability.
- External publisher monetisation/AdSense-like network is a separate future business case, not a substitute for the B2B visibility requirement.

## Stage 1 — Onboarding and Customer One readiness

### Stage objective
A real business can safely discover Avenize, sign up or accept an invitation, create/join its workspace, configure relevant tools and roles, complete a first meaningful workflow, and understand the value. The platform must be reliable and private before growth is amplified.

### Priority 0 — Repository truth and production defect recovery
- Confirm connected repo, default branch, current main SHA, active branches, PRs, CI and actual production release SHA.
- Reconcile open PRs and duplicate implementations; inspect the real current code before changing it.
- Refresh the master defect/risk register and label source/test/live status separately.
- Fix production-impacting quick wins: crashes, broken routes, broken auth/invites, critical UX overlap, errors, missing permissions and broken workflows.
- Confirm Cloudflare is the authoritative production route; Vercel remains guarded/disabled unless explicitly changed.
- No route switch or deployment without explicit approval.

**Acceptance:** exact repo/SHA; every critical defect has owner/status/evidence; no duplicate work; critical journeys have reproducible tests.

### Priority 1 — Signup, identity and invitation lifecycle
- Public value proposition, trust, pricing and lead capture.
- Self-signup, email verification, password reset/recovery, OAuth and MFA paths where enabled.
- Invited-user flow: accept invitation, verify identity, join correct workspace, role-specific welcome and assigned responsibilities.
- Secure session, expiry, replay protection, invitation expiry/revocation and duplicate account handling.
- Welcome, verification, invitation, security and billing emails with delivery, retries, bounce/failure evidence.
- Safe return paths after login/OAuth/MFA/verification without open redirects.

**Acceptance:** owner and invited user complete their distinct journeys; tenant/workspace and role are correct; email delivery failures are visible and recoverable.

### Priority 2 — Business setup and adaptive onboarding
- Business profile, country, locale, industry, sub-industry, business model, size/maturity and goals.
- Ask only what is needed at the right moment; explain why information is requested.
- Module/tool-stack selection and user-configurable navigation.
- Adaptive dashboards/navigation by role, responsibilities, permissions, enabled modules and business context.
- Authorized features remain discoverable; unavailable features explain why.
- Invite staff, define departments/teams, responsibilities and access.
- First useful action, guided checklist, contextual help and Sarah guidance.
- Optional B2B visibility intent: find customers, suppliers, professional services, partners, or manage operations only.
- Public showcase setup is opt-in, draft/private by default, field-level visibility, owner preview and explicit publish action. It must never block workspace activation.

**Acceptance:** customer can skip optional marketing setup; no public exposure without explicit publication; first meaningful action is measurable.

### Priority 3 — Customer One operating workflows
- Verify critical existing CRM, sales, finance, invoicing, payments, people, operations, tasks/projects and files workflows.
- Offline invoice creation: local persistence, safe PDF, duplicate prevention, sync queue, conflict handling, payment status verification and recovery.
- HR lifecycle: recruitment, structured job-related screening/interviews, references, employee onboarding, appraisals, development and offboarding. Do not use facial-expression/deception inference.
- Supplier/vendor records and procurement connected to purchase orders and finance.
- SOPs, policies, checklists, approvals and internal controls.
- Business Playbooks connected to real records and actions, not static content alone.
- No new large module before the first-customer critical path is stable.

**Acceptance:** selected Customer One workflows pass end-to-end with real authorised accounts and no fake/demo data.

### Priority 4 — Platform foundations and experience
- RLS/tenant authorization audit, permissions, audit logs, session and API security.
- Shared components and design tokens; responsive, accessible, light/dark/system and no content overlap/clipping.
- Error/empty/loading/success/retry states, notifications, search and activity timeline.
- File storage and permissions; import/export; data portability.
- Observability, backups, restore test, migration discipline and job recovery.
- Unit, integration, database/RLS/RPC, security, browser, mobile, accessibility, offline and performance checks.

**Stage 1 exit gate:** Customer One onboarding and selected core workflows are independently verified; critical security and reliability findings closed; production evidence recorded; owner approves any release.

## Stage 2 — Avenize Ads Gate and acquisition readiness

### Stage objective
Certify that Avenize itself can acquire customers responsibly and measure the path from first visit to activated paying business. This gate does not mean the B2B promotion product is complete or enabled.

### Priority 0 — Product and funnel truth
- Ensure landing pages, pricing, product claims, contact/support, privacy and terms accurately describe the shipped product.
- Remove public exposure of isolated provider test-payment links; test transactions never grant subscription entitlements.
- Confirm canonical funnel events: page view → onboarding start → signup → business created → onboarding complete → workspace activated → checkout → provider-verified payment → subscription entitlement.
- Preserve first-touch/last-touch UTM and referrer attribution safely.
- Analytics is best-effort and never blocks signup, onboarding, payment or app use.

### Priority 1 — Consent, privacy and advertising tags
- Consent model by jurisdiction and purpose.
- Non-essential analytics/advertising tags remain off until appropriate consent.
- Meta Pixel/GA4 or selected measurement configuration, CSP and network evidence.
- Consent withdrawal, preference changes, retention and privacy notice.
- No sensitive data or private workspace records sent to ad platforms.
- Validate server-side and browser-side event deduplication.

### Priority 2 — Payments and revenue attribution
- Paystack initiation, provider verification, webhook signature/idempotency, ledger, subscription entitlement, receipts/email, retries, cancellation, refund and reconciliation.
- Browser redirect is never payment proof.
- Exactly one purchase event and one attributed revenue record for one verified successful payment.
- Test payment is isolated and cannot activate a real subscription.
- Regional pricing/currency and tax treatment are explicit.

### Priority 3 — Release and production assurance
- Cloudflare Worker and custom-domain route verification.
- Signup → business creation → onboarding → workspace activation → checkout production E2E.
- CI/build/typecheck/unit/integration/security/schema/browser/mobile checks.
- Migration replay and rollback/recovery rehearsal.
- Backup/PITR and RPO/RTO evidence.
- Performance, rate limiting, abuse, incident response and support readiness.
- Google OAuth/PKCE and other configured auth journeys.
- Exact SHA, logs, screenshots/test reports, production smoke checks and independent validation.

### Priority 4 — Growth campaign readiness
- Define ICPs for Avenize: business type, maturity, industry and real operational need.
- Define value proposition and truthful positioning for each segment.
- Content, SEO, referral and partnership campaigns.
- Track activated/retained businesses and qualified opportunities, not just traffic.
- Budget caps, approval, campaign pause and incident owner.
- No external paid acquisition until Ads Gate returns supported GO and required live evidence is attached.

**Stage 2 exit gate:** current Ads Readiness command and evidence register support GO; consent, attribution, verified payments, production journeys, security and release controls are independently verified. A GO is not inferred from historical reports or source presence.

## Stage 3 — Post-Ads Gate: B2B visibility, discovery, marketplace and category leadership

### Stage objective
Turn Avenize into a place where businesses can show what they do, discover other businesses, find customers/suppliers/experts, promote offers, form partnerships and transact. Expand the adaptive operating platform into a trusted business growth ecosystem.

### Priority 0 — Public/private data architecture
- Canonical public business profile projection separated from private workspace records.
- Explicit field-level publication controls and preview.
- RLS and server-side public read boundary; no broad table exposure.
- Business identity verification levels and credentials evidence.
- Publication, unpublish, takedown, moderation, audit and correction.
- SEO metadata and shareable public pages without leaking private records.

### Priority 1 — B2B business showcase MVP
- Public business profile, logo, description, industry/sub-industry, business model.
- Products/services/capabilities, problems solved and customer business types served.
- Service regions, remote/cross-border availability, languages and contact preferences.
- Portfolio, case studies, licences/certifications and evidence with consent and expiry.
- Public CTA: enquire, request quote, request catalogue, book, partner or buy.
- Profile owner/editor roles and owner approval.
- Shareable profile and analytics.

**Acceptance:** business can create, preview, publish, edit, unpublish and share its profile; public user sees only approved fields.

### Priority 2 — B2B discovery and relevance
- Directory and search by need, service/product, industry, category and geography.
- Filter by business type, capability, verified status, availability, language and price/quote preference.
- Organic ranking based on relevance and trustworthy evidence.
- Explain recommendations; allow correction, reporting and appeals.
- Similar providers, saved providers, comparisons and shortlists.
- Buyer need posts and RFQs.
- Clear separation between organic results and sponsored placements.

**Acceptance:** representative buyers find relevant providers; relevance and ranking quality are tested; no pay-to-win override of relevance/safety.

### Priority 3 — Enquiry, CRM and quote lifecycle
- Enquiry/contact forms, spam/rate limits, source attribution and consent.
- Business-to-business introductions and controlled messaging.
- Enquiry becomes a CRM lead in the recipient's own tenant.
- Response SLA, assignment, reminders, qualification and status.
- RFQ with requirements, attachments, quantity, delivery region and deadline.
- Provider response, clarification, quote, quote expiry, negotiation and acceptance.
- Appointment/consultation booking and follow-up.
- Measure qualified enquiries and actual outcomes.

**Acceptance:** full enquiry-to-CRM-to-quote lifecycle passes with tenant isolation and duplicate prevention.

### Priority 4 — Business promotion MVP
- Campaign objectives: visibility, qualified enquiries, RFQs, bookings, catalogue requests, distributor/partner recruitment, event/training promotion and orders.
- Promote profile, service, product, offer or capability.
- Audience strategy based on business need, industry, organisation context, geography and declared intent.
- Organic and paid options; clearly labelled sponsored placements.
- Campaign budgets, schedule, caps, approvals, pause/end and billing records.
- Creative, CTA, landing/profile destination and policy review.
- Reporting on eligible reach, clicks, qualified enquiries, quote conversion and sales where verifiable.
- No guaranteed leads/sales and no hidden paid ranking.

**Acceptance:** advertiser can create, preview, approve, fund, pause and report a campaign; spend caps and disclosure work; outcomes are not fabricated.

### Priority 5 — Audience intelligence and external platform adapters
- Avenize Audience Intelligence Engine and business-oriented Audience Graph.
- Business needs, buying scenarios, category intent, service coverage and organisation context.
- Distinguish organisation-level need from individual employee personal behaviour.
- Platform-specific adapters for Meta, X and LinkedIn; do not assume their targeting controls are identical.
- API versioning, scopes, review, policy compatibility, token security, rate limits, sync and failure handling.
- Export only authorised data and permitted conversion events.
- Experiments across audiences, messages, offers and channels.
- Optimise for qualified leads, revenue and margin rather than click-through alone.

### Priority 6 — Marketplace transaction lifecycle
- Seller/provider registration, verification and catalogues.
- Products, digital products, services, contracts, subscriptions, wholesale/distribution, hire, training and events.
- Price lists, quote-based pricing, tiers, MOQ, lead time, delivery region and service availability.
- Cart/order or quote acceptance, purchase order, contract, booking and payment.
- Provider fulfilment, delivery/service execution, acceptance and support.
- Payment verification, refunds, disputes, commissions, reconciliation and invoices.
- Authentic reviews and repeat purchase.
- Integrate buyer/seller CRM, Procurement, Inventory, Operations and Finance without cross-tenant data exposure.

**Acceptance:** full buyer/seller lifecycle passes in a controlled environment before commercial launch.

### Priority 7 — Professional and partner ecosystem
- Consultant/coaching/accounting/agency workspace with multiple client businesses.
- Client-authorised diagnostics, reports, improvement programmes and progress.
- Referral links, attribution, partner pipeline and consented client handoff.
- Partner agreements, certification, enablement, training and co-marketing.
- Referral/commission calculation, dispute and reconciliation.
- Institution, incubator, association, bank, university and technology partner programmes.
- Agency Ads Studio and campaign management for multiple clients with strict tenant/account separation.

### Priority 8 — Advanced industry-native leadership
- Deep vertical journeys, not just templates: domain entities, records, SOPs, approvals, compliance, KPIs, reports and edge cases.
- Industry-specific marketplace categories, capability schemas and buyer/supplier workflows.
- Industry benchmarks with data provenance, minimum cohort size and privacy protection.
- Business playbooks tied to Business Brain, tasks, owners and outcome evidence.
- Advanced AI agents after tool permissions, audit, approval, reliability and recovery are certified.
- Unified documents, spreadsheets, presentations, file management and collaboration.
- Offline-first workflows, global tax/localisation and cross-border commerce.
- Website/storefront builder and customer conversations linked to CRM, sales and orders.

### Priority 9 — Future separate business case
- External publisher network/AdSense-like monetisation only if there is a defined B2B publisher need, inventory quality, advertiser demand, contracts, fraud controls, payout and tax operations.
- It is not the current meaning of the user's B2B advertising requirement and must not divert resources from business-to-business showcase, discovery and promotion.

**Stage 3 exit gate:** B2B showcase, discovery, promotion and marketplace lifecycle are independently tested, secure, measurable and operationally supportable; each feature has clear eligibility, privacy, moderation, dispute and recovery controls.

## Cross-stage workstream ownership

| Workstream | Stage 1 | Stage 2 | Stage 3 |
|---|---|---|---|
| Core platform/reliability | P0 | certify | scale |
| Onboarding/workspace | P0 | funnel evidence | B2B intent/profile activation |
| Security/governance | P0 | certify consent/release | public/private, marketplace trust |
| People/HR | core customer flows | acquisition claims evidence | advanced vertical HR |
| Finance/accounting | invoicing/payment correctness | payment attribution | marketplace ledger/commission |
| CRM/sales | first useful workflows | funnel integration | enquiry/RFQ/quote lifecycle |
| Operations/procurement | supplier and stock basics | conversion evidence | supplier discovery/marketplace |
| Projects/productivity | essential workflows | marketing assets/reporting | full productivity suite |
| Knowledge/process | SOPs and playbooks | public content controls | partner/industry knowledge |
| BI/audits | business state baseline | funnel and gate metrics | audience, marketplace and profitability intelligence |
| Industry/marketplace | capture industry context | define ICPs | B2B discovery and commerce |
| AI/automation | safe Sarah and workflow help | campaign analysis | Audience Intelligence and advanced agents |
| Growth/partnerships | referral foundations | Avenize acquisition | partner network and client workspace |
| Ads Studio/targeting | architecture only | Avenize gate is separate | customer B2B promotion and external adapters |

## Master register structure

Maintain one row per requirement with:
- ID and title.
- Business outcome and user.
- Stage and priority.
- Surface/deep/specialist scope.
- Existing implementation and source paths.
- Database/API/permissions/integrations.
- Dependencies and migration impact.
- Failure/edge cases.
- Acceptance criteria.
- Unit/integration/database/RLS/security/browser/mobile/offline/performance tests.
- Evidence URL/ref and exact commit SHA.
- Status, owner, blocker, risk and closure date.

Initial requirement families:
- AV-CORE-* platform/reliability.
- AV-ONB-* onboarding.
- AV-SEC-* identity/security/governance.
- AV-HR-* people.
- AV-FIN-* finance.
- AV-CRM-* customer/sales.
- AV-OPS-* operations/procurement.
- AV-WORK-* productivity/projects.
- AV-KNOW-* knowledge/process.
- AV-BI-* intelligence/audits.
- AV-IND-* industry/marketplace.
- AV-AI-* Business Brain/Sarah/automation.
- AV-GROW-* acquisition/partnerships.
- AV-BIZ-* business showcase.
- AV-DISC-* B2B discovery.
- AV-PROMO-* business promotion.
- AV-AUD-* audience intelligence.
- AV-MKT-* marketplace transactions.
- AV-TRUST-* public/private/trust.
- AV-ATTR-* attribution.

## What is still missing before we can claim the architecture is complete

These are explicit architecture review tracks, not claims that every item is absent:
1. Domain map and canonical entity/relationship dictionary, including which existing tables/services are authoritative.
2. Tenant/workspace/branch/multi-business access matrix and delegated partner access model.
3. End-to-end event catalogue, event ownership, idempotency and data lineage.
4. Entitlement and billing matrix across plans, add-ons, usage and region.
5. Offline/sync contract for each workflow that claims offline support.
6. Integration catalogue and external API lifecycle/version/deprecation strategy.
7. Data governance: classification, retention, deletion, export, consent and residency.
8. Security threat model, abuse cases, incident response and recovery exercises.
9. Backup/restore/PITR and measured RPO/RTO.
10. Performance budgets, load/capacity model and queue/worker scaling.
11. Accessibility and responsive/mobile acceptance standard.
12. QA strategy with reliable CI and independent validation.
13. Operational support model: customer support, disputes, moderation, service status, incident ownership and SLAs.
14. Financial operating model: pricing, tax, refunds, commissions, chargebacks, payout reconciliation and audit.
15. Product analytics and experimentation governance.
16. Industry extension governance so vertical customisation does not fragment the core platform.
17. AI evaluation, safety, permission enforcement, provenance, human approval and rollback.
18. Release governance and a current, evidence-backed feature certification ledger.

## Immediate implementation sequence

1. Refresh main SHA, active PRs, deployment state, open defects and current tests.
2. Reconcile Customer One and Ads Gate PRs; close duplicates and identify true blockers.
3. Build the master requirement register from the stage map; label every requirement Not assessed until source and tests are checked.
4. Fix P0 customer onboarding/production quick wins in code, one batch at a time.
5. Verify stage 1 end-to-end; no production release without approval.
6. Close Ads Gate evidence gaps only after source and production verification.
7. Implement B2B showcase privacy/data contract, then showcase, discovery, enquiries and CRM integration.
8. Implement promotion and audience intelligence, then external adapters.
9. Implement marketplace transactions and partner ecosystem after payment and operational controls.
10. Consolidate related changes, run full verification, independent validation and certification; then seek explicit deployment approval.

This plan is a governing baseline, not a claim that every historic requirement or current repository implementation has already been audited. Reconciliation against all current source, PRs, migrations, production state and previous registers remains mandatory before assigning implementation status.
