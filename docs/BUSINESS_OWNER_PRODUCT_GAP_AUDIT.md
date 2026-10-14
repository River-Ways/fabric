# Avenize Business-Owner Product Gap Audit

**Purpose:** Identify risks and product gaps that a global Business Operating System owner should investigate beyond the previously discussed role/tool coverage.
**Evidence baseline:** Repository documentation and targeted source-search evidence at commit `59305f8e6adb25e985d557852eb9e64278853c27`, including `GLOBAL_PRODUCT_GROWTH_READINESS.md`, `AVENIZE_FEATURE_READINESS_MATRIX.md`, `docs/FEATURE_REVIEW.md`, `LAUNCH_GATE.md`, `docs/operations/MOBILE_STORE_LAUNCH.md`, and `docs/mobile/STORE_RELEASE_GATE.md`.
**Important:** This is a repository-grounded risk assessment, not a fresh live production audit. Several documents conflict or are dated; every status below must be reconciled with current source, live migrations/configuration and real user journeys before being treated as current fact.

## Executive judgement

The biggest risk is not simply that Avenize lacks another vertical. It is that the product's breadth may outrun the evidence that every important workflow is complete, discoverable, secure, localized, supportable and commercially viable. The repository has broad capability foundations, but the readiness docs themselves identify major remaining work around global money, localization, offline/mobile, enterprise identity, integrations, data residency, acquisition, onboarding/customer success, and industry-specific depth.

**Owner's rule:** No feature is “done” because a route, table, migration, or specification exists. It is done only when a target user can complete the real lifecycle with correct permissions, durable data, recovery, reporting and production evidence.

## 1. Highest-risk gaps to investigate first

| Priority | Gap / business risk | Evidence in repository docs | Owner's required action / acceptance evidence |
|---|---|---|---|
| P0 | **Trustworthy money across currencies and jurisdictions** | `GLOBAL_PRODUCT_GROWTH_READINESS.md` labels end-to-end multi-currency ledger, FX gain/loss, tax rules, localized numbering/payment rails, refunds/chargebacks, payout reconciliation and failed-payment recovery as critical gaps. | Trace subscription billing separately from customers' invoices. Prove base/transaction currencies, immutable FX snapshots, rounding, realized/unrealized FX, taxes, credits/refunds, chargebacks, payout reconciliation and audit trail. No unsupported country-compliance claims. |
| P0 | **Business structure and consolidation** | Same readiness document flags multi-entity organization hierarchy and entity-specific reporting/permissions as critical, while also noting an organization/subsidiary model and consolidated metrics RPC. | Resolve the contradiction: verify the current schema, live migration state, entity-level permissions, intercompany flows and consolidated-report correctness using seeded multi-entity fixtures. |
| P0 | **Global localization is not just a language picker** | The document reports 10 locales but only a small fraction of pages using the locale system. | Audit all app routes, emails, PDFs, errors, dates, numbers, currencies, time zones, working calendars, RTL and fallback behavior. Add coverage gates and missing-key telemetry. |
| P0 | **Recovery, resilience and security operations** | Readiness doc calls for backup restore evidence, RPO/RTO, key rotation, file scanning strategy, webhook replay protection, abuse monitoring, public API rate limits, incident process and live production verification. | Run a restore drill; document recovery targets; test session revocation, upload validation, replay/idempotency, abuse limits, admin audit and rollback. Verify production-served headers/configuration. |
| P0 | **Production truth versus repository truth** | `LAUNCH_GATE.md` distinguishes code/db/live evidence and still has live payment and live-auth gates open. Other readiness docs mention external verification blockers. | Maintain one release evidence ledger with exact deployed commit, applied migration inventory, deployed Edge Function versions, Cloudflare build identity, authenticated smoke results and payment evidence. No “ready” label from local tests alone. |
| P1 | **Employee onboarding and activation** | `docs/FEATURE_REVIEW.md` records onboarding progress as UI-only/partial; other later matrices report onboarding as OK. This is a direct documentation conflict. | Inspect current implementation and live behavior. Measure signup → create company → invite teammate → add first record → complete first meaningful workflow. Progress must persist and resume after refresh/re-login. |
| P1 | **Role-aware reports and operational decision trust** | Broad role model exists; report-scope audit is tracked separately. Metrics docs define governed calculations, but all consumers and exports still require evidence. | Test every report by role and record relationship, filters, drilldowns, exports and cross-tenant denial. Reconcile financial totals to canonical source records. |
| P1 | **Offline/poor-network operation and field workflows** | Readiness doc explicitly lists offline drafts/queue/conflict resolution, idempotent replay, barcode/QR, push/deep links and real-device verification as missing or incomplete. | Decide which workflows must work offline first (attendance, tasks, notes, inventory counts, quotes). Build only with explicit sync/conflict rules; otherwise clearly label online-only. |
| P1 | **Mobile store release and native commercial rules** | Mobile release docs require signed builds, device verification, privacy/store declarations, deep links and platform-specific subscription-billing compliance. | Verify Android and iOS on real devices; ensure web checkout is not exposed in native contexts where store rules require native billing. Keep mobile release separate from web launch certification. |
| P1 | **Customer migration and import-led adoption** | Readiness doc lists CRM migration, CSV/Excel mapping and validation, broader API coverage and integration health as gaps/opportunities. | Build safe import preview → field mapping → validation → dedupe → dry run → import → error report/rollback. Support export portability and prove imported data remains tenant-scoped. |
| P1 | **Integration ecosystem is incomplete** | Readiness doc identifies accounting/bank, Google/Microsoft calendar and identity, email sync, storage, messaging, ecommerce/POS, payroll providers, OAuth app connections and integration health as needed. Public API is described as read-only in the current readiness matrix. | Publish a supported-integration roadmap and API contract. Each connector needs scopes, secrets handling, health, retries, rate limits, sync history and disconnect/delete behavior. |
| P1 | **Customer success and retention loop** | Readiness doc identifies guided demo, qualification, lead routing, onboarding checklist, health score, renewal/expansion alerts, churn risk, status communication, feedback and migration concierge as incomplete/partial. | Instrument activation, time-to-value, weekly active teams, workflow completion, support response/resolution, retention, expansion and churn. Make customer feedback actionable, not just stored. |
| P1 | **Growth/marketing system has a funnel gap** | Readiness doc reports discovery content is not populated at launch quality and campaign ROI attribution is partial. | Verify analytics events and consent; populate useful content; connect source → landing page → signup → activation → paid → retained revenue. Validate server-side attribution where needed and measure lead quality/CAC/payback, not traffic alone. |
| P1 | **Pricing and subscription lifecycle beyond checkout** | Readiness doc calls for market pricing, tax, upgrade/downgrade/proration, refunds/cancellations, failed-payment recovery, annual contracts and multi-entity pricing. | Exercise every subscription state, invoice history, cancellation effective date, grace period, retries, refunds, entitlement rollback and plan changes. Separate Avenize subscription money from customer business money. |
| P1 | **Customer support and service-level accountability** | Support/tickets exist, but readiness doc asks for support SLA, customer-visible incident/status communication, in-product feedback and feature request pipeline. | Verify ticket ownership, SLA clock, escalation, customer visibility, reopen, resolution feedback and service health notices. |
| P1 | **Data lifecycle and privacy** | Readiness doc says data residency is not implemented; retention/deletion is partial, with recurring execution and destructive end-to-end certification outstanding; export has a documented artifact ceiling. | Prove export completeness, deletion dependency handling, retention schedule execution, legal hold, processor inventory, subprocessors, privacy requests and artifact expiry. Publish accurate data-location disclosures. |
| P2 | **Industry depth beyond horizontal CRUD** | Readiness doc lists manufacturing/BOM, retail POS/barcodes/receipt printing, field service/construction, property, distribution and education as vertical depth opportunities. | Choose one or two target segments from actual customer demand. Create configurable industry packs and lifecycle tests, not product forks. Do not build all verticals before horizontal workflow quality is proven. |
| P2 | **AI as an operating layer, not a chatbot** | Readiness doc says natural-language querying is deferred and generative intelligence is not yet the primary operating interface; it calls for evidence-linked answers, permission-aware AI, approval for consequential actions and cost/security controls. | Gate AI by source provenance, permissions, confidence, cost budgets, prompt-injection defenses, action preview/approval and audit trail. Keep deterministic core workflows usable when AI is unavailable. |
| P2 | **Commercial trust and enterprise readiness** | Readiness doc identifies data residency, SSO/provisioning, DPA/privacy workflows, security questionnaire evidence, vulnerability disclosure and formal control roadmap as unfinished. | Provide an honest trust center, status page, incident communication, data processing/subprocessor disclosures, security contact, SSO/SCIM roadmap and auditable access lifecycle. Never imply SOC 2/ISO certification without independent certification. |

## 2. The capability gaps that feature lists usually miss

These are cross-cutting product capabilities, not new verticals:

1. **A first-30-minutes success path:** every new business knows what to do first, can import existing data, invite the right people, and reaches one meaningful result quickly.
2. **A lifecycle contract for every entity:** allowed states, who can transition them, required fields, reversals, audit history and downstream effects are explicit.
3. **One activity/history view across the business:** people can understand what happened to a customer, deal, invoice, project, ticket or employee without stitching together modules.
4. **A work-routing contract:** assignments, approvals, due dates, escalation and notifications share one consistent behavior and never silently disappear.
5. **A trustworthy reporting contract:** definition, source, currency, period, freshness, permissions, sample-size confidence and drilldown are visible.
6. **A data portability contract:** safe imports and complete exports are product features, not emergency admin scripts.
7. **An integration operations contract:** each sync has a status, last successful run, failure reason, retry and disconnect path.
8. **A recovery contract:** every critical write, payment, webhook and background job has idempotency, observability and safe recovery.
9. **A customer trust contract:** transparent data handling, security communication, support ownership, incident updates and honest feature status.
10. **A product telemetry contract:** instrument time-to-value and workflow success without collecting unnecessary personal data.
11. **A change-management contract:** feature flags, migration compatibility, release notes, rollback and tenant-safe staged rollout.
12. **An accessible-by-default contract:** keyboard, screen reader, contrast, zoom, reduced motion, touch targets, localization expansion and RTL tested in actual workflows.

## 3. Critical contradiction: Avenize's status documents disagree

The repository contains older `docs/FEATURE_REVIEW.md` claims that Dashboard, CRM deals, Tasks and Reports are hardcoded/demo-only, onboarding is partial, and several modules are incomplete. A newer `AVENIZE_FEATURE_READINESS_MATRIX.md` marks many overlapping capabilities as OK, but dates from 2026-08-29 and itself records some integrations/deployment gates as blocked. `GLOBAL_PRODUCT_GROWTH_READINESS.md` (2026-09-26) then identifies further global-market and production gaps.

This does **not** prove the older findings remain true. It proves the status records need reconciliation. The next audit must inspect current source and production rather than copy any one document's status.

Create a canonical evidence ledger with these fields:
- capability and user journey;
- source files/routes/RPCs/tables/policies/edge functions;
- code status;
- test status and command/run ID;
- live migration/configuration status;
- production journey evidence;
- affected roles/tenants;
- severity and business impact;
- accountable owner and dependency;
- last verified date and exact commit/deployment.

Allowed status values: **Verified end-to-end**, **Partial**, **UI-only**, **Schema-only**, **Blocked by external credential/platform**, **Not implemented**, **Conflicting evidence**, **Not yet verified**.

## 4. The test I would use as the owner

Select a realistic small business and one growing multi-team company. Starting from a new account, attempt to run these journeys without manual database edits or developer help:

1. Sign up, configure business/country/timezone/currency, import existing contacts, invite staff and assign role-based responsibilities.
2. Create a lead, follow up, issue a quote, win the deal, deliver work, invoice, collect payment and reconcile it.
3. Submit a purchase request, approve it, create a PO, receive stock, match the supplier bill and reconcile payment.
4. Record attendance, request leave, approve it, process payroll and restrict private employee data.
5. Complete project work, record time/cost, invoice the client and report margin.
6. Receive a support ticket, assign an owner, track SLA, resolve it and capture customer feedback.
7. Open each report as owner, manager, staff and finance; verify scoped numbers, drill-down and export.
8. Lose network during a supported field workflow; recover without duplicated or lost writes.
9. Cancel a subscription or refund a transaction; verify entitlements, ledger, email and audit state.
10. Export the company's data, request deletion, and verify the documented lifecycle.
11. Restore from backup and recover a failed scheduled job/webhook.
12. Repeat the relevant cases with a second business to prove no cross-tenant exposure.

A failed journey becomes a tracked defect with a reproducible case—not a vague “module incomplete” note.

## 5. Recommended execution order

### Gate A — Release truth and security
Reconcile current branch/PRs, production commit, migration inventory, auth, tenant isolation, payment lifecycle, backups/restore and Cloudflare-served behavior. Resolve external blockers honestly.

### Gate B — Adoption and role coverage
Onboarding persistence, import path, role-aware home, actionable work inbox, complete CRUD persistence, reports/exports and accessible responsive UX.

### Gate C — Core operational lifecycles
CRM-to-cash, procure-to-pay/stock, employee-to-payroll, project-to-profitability, ticket-to-resolution. Reuse canonical entities and event bus.

### Gate D — Global readiness
Multi-currency ledger/tax, localization coverage, organization consolidation, privacy/retention, integration framework and low-connectivity policy.

### Gate E — Growth and scale
Customer success, integration gallery, industry packs, enterprise identity/data residency where target buyers require them, and evidence-backed AI workflows.

Do not interpret this as a mandate to build every item before the first ads. For the immediate launch, separate **paid-acquisition blockers** from **post-launch/global-expansion roadmap**. Do not advertise a capability as available until its own end-to-end evidence is green.

## 6. Immediate next action

Use this audit to extend the current all-user workstream. First reconcile contradictory readiness documents and inspect the current implementation for the highest-impact user journeys. Do not add more features until the evidence ledger identifies what is truly absent versus already present but unverified.

**Not claimed:** no current production tests were run for this document; no app behavior was changed; no deployment was performed.
