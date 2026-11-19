# Avenize Five-Principles Product Implementation

**Status:** Implementation contract and staged delivery plan  
**Target:** Pre-Ads foundations on the isolated Ads Gate product-integration candidate; advanced intelligence post-Ads  
**Branch:** `feat/business-performance-foundations-20261119`  
**Safety:** No production writes, migrations, deployments, billing changes, live payments, or merges are authorized by this workstream.

## Product doctrine

Avenize helps businesses become more productive, cash-efficient, durable, simple to operate, and predictable in revenue.

The five principles are product requirements, not marketing-only language:

1. **Leverage:** increase useful business output without proportional increases in time, headcount, or operating cost.
2. **Capital velocity:** shorten the time between committing capital, creating value, invoicing, collecting cash, and redeploying it.
3. **Lindy / durability:** preserve useful institutional knowledge, decisions, relationships, and repeatable processes while allowing outdated practices to be retired.
4. **Simplicity:** reduce fragmented tools, duplicated data entry, unnecessary hand-offs, and decision friction.
5. **Recurring revenue:** help customers establish, deliver, bill, renew, and retain repeatable customer relationships.

The doctrine applies twice: Avenize must operate with these economics itself, and the product must help each customer improve theirs.

## Repository reuse rules

Do not create parallel systems where Avenize already has a canonical source:

- Business activity: `business_events` and its canonical emitter/dispatcher.
- Governed metrics: `metric_definitions`, `kpi_metrics`, `refresh_business_metrics`, and `metric_definitions_with_values`.
- Business health and recommendations: the existing health, claims/recommendation, and outcome paths.
- Operational work: existing CRM, projects, tasks, meetings, chat, approvals, finance, inventory, purchasing, and HR workflows.
- Business memory: existing decision log, organizational memory, event history, and audit records.
- Commercial subscriptions: the existing subscription, entitlement, pricing, and payment-provider contracts.

A route, table, migration, RPC, or document is not proof of a working lifecycle. Reuse is conditional on source inspection, tenant/role authorization, tests, and runtime evidence.

## Pre-Ads: ship the foundations

### P0 — Simplicity and connected business experience

**Reuse:** active-business context, role-aware dashboard, existing global search/command palette, notifications, Business OS navigation, and existing onboarding.

**Deliver:**
- One coherent entry point for work, attention items, business health, and next actions.
- Consistent active-business and selected-staff context across every included module.
- Search results and navigation that respect the active business and the caller's permissions.
- Clear loading, empty, stale-data, error, and insufficient-data states.
- No second dashboard formula or duplicate activity feed.

**Acceptance:**
- A user with access to multiple businesses sees only the selected business's authorized records.
- Switching businesses refreshes every affected panel and action context.
- A failed optional intelligence request does not break core work.
- Keyboard, mobile, reduced-motion, and accessibility checks pass for touched surfaces.

### P0 — Leverage and team execution

**Reuse:** existing AI assistance, task/project workflows, meeting and chat capabilities, approvals, automation engine, and business event bus.

**Deliver:**
- Complete meeting-to-action flow: capture decisions, assign owners, create linked tasks, and notify the right people.
- Reusable workflow templates for common business processes.
- Automation status, failure visibility, safe retry, and audit history.
- Human approval before consequential AI actions; permission checks remain server-side.
- Team coordination linked to canonical customers, projects, tasks, and meetings.

**Acceptance:**
- Every created action has a tenant, owner, source record, due/state information where applicable, and an audit/event trail.
- Retries are idempotent and do not duplicate invoices, tasks, messages, or payments.
- AI cannot bypass RLS, role checks, approval requirements, or financial controls.
- Users can complete the core workflow without AI being available.

**Implemented on the current candidate:**
- The Automations workspace reads the existing `automation_health_with_dlq(p_business_id)` RPC for the active business.
- The panel reports failed runs, recovered runs, dead-lettered runs, average retries to successful recovery, and the existing dead-letter queue details for operator review.
- The panel labels these as all-time operational reliability signals. It does not present them as productivity or time-saved metrics.
- The RPC checks membership through `get_current_staff()` and joins run records to automations filtered by the requested `business_id`. The client does not replace this server-side authorization with a client-only filter.
- The client hides automation cards until their loaded business ID matches the active business ID. It clears automation cards, run history, selected staff, reliability data, run drawers, and builder selections when the business changes. It does not carry forward the previous business's automation data.
- Focused component tests cover populated results, an empty dead-letter queue, service failure, and unauthorized access.
- These are operational reliability signals. They are not measures of employee productivity, time saved, cost saved, or revenue leverage. Those measures remain unimplemented until supported by governed before/after evidence.
- The Executive Cockpit's Leverage principle now links directly to the Automations workspace and states the distinction between execution reliability and measured productivity.

**Verification boundary:** source changes and test cases are committed. Runtime test execution, tenant-switch browser verification, and exact-SHA CI are not certified yet.

**Customer Success identity and tenant-switch safeguard:**
- The Customer Success workspace uses the stable `contacts.id` relationship through `customer_success_accounts.contact_id`; it does not identify customers by display name.
- Account, contact, staff, and action reads are filtered by the active `business_id`.
- Every query in the four-part Customer Success load is now checked. If any account, contact, staff, or action query fails, the page rejects the incomplete load and shows an error instead of silently presenting missing relationship data as an empty result.
- The active-business ref is updated in a layout effect, so a response from the previous business is rejected immediately after the new business commits; the request-generation check remains in place as a second guard.
- The page clears previously loaded records when a new business load starts and accepts an asynchronous response only when both its request generation and active business ID still match.
- The page does not render account data until the new business's records have loaded. This is a client-side stale-response safeguard; it does not replace database RLS or prove cross-tenant isolation.
- The existing Customer Success migration applies tenant RLS to its account and action tables. A follow-on migration, `20261119223000_customer_success_tenant_relationship_constraints.sql`, adds same-business composite foreign keys for account-to-contact, account-to-owner, action-to-account, and action-to-owner relationships. The constraints are `NOT VALID`: PostgreSQL enforces them for new or updated rows, while historical rows remain unvalidated until a separate audit and validation step. The migration adds unique `(business_id, id)` indexes to the referenced tables and uses column-scoped `ON DELETE SET NULL (owner_id)` so deleting an owner does not null the required tenant key.
- Added four negative cross-business insert assertions to `tests/database/04_rls_attack_suite.sql`. They run as the database owner so RLS cannot mask a missing foreign-key rule, and they check contact, owner, account, and action relationships. Valid same-business fixtures provide positive controls.
- This migration and test change are committed to the isolated candidate only. The SQL suite has not been executed in this session. The migration has not been applied to production or replayed against PostgreSQL. Existing-row mismatch counts, exact-SHA migration replay, full RLS attack suite execution, and independent review remain open; do not claim complete relational tenant isolation until those checks pass.
- Invoices and legal contracts now support optional tenant-scoped links to `contacts.id`. Historical records and legacy invoice callers may remain unlinked. Do not infer recurring revenue or retention by matching customer names or email strings.

### P0 — Capital-velocity visibility

**Reuse:** canonical invoices, payments, expenses, purchase orders, inventory/stock movements, projects, and governed finance metrics.

**Deliver:**
- One traceable view of billed revenue, collected cash, outstanding receivables, overdue receivables, and collection period.
- Visibility into low/slow-moving stock where source data supports it.
- Project revenue/cost visibility only where costs are reliably linked to projects.
- Drill-through from every number to its authorized source records.
- Clear separation between Avenize subscription billing and each customer's own business invoices/payments.

**Acceptance:**
- Financial totals reconcile to canonical records for the same business, currency, and period.
- The current collection-period SQL uses payment-record creation time rather than `payments.date`; until the governed refresh logic is corrected, label it as a payment-recording-lag proxy.
- The Executive Cockpit labels this existing measure `Payment-recording lag (proxy)` and discloses the limitation. The governed SQL itself remains unchanged pending a versioned migration and replay.
- The current inventory movement metric counts distinct products with sale/return transactions. It does not calculate units sold divided by average stock. Do not call it inventory turnover.
- Invoices are never represented as collected cash.
- No fabricated project margin, cash conversion cycle, inventory turnover, or forecast is shown where required source data is missing.
- Currency, timezone, period boundaries, freshness, and insufficient-data conditions are visible.
- No live payment or production ledger write is part of this pre-Ads work.

### P1 — Durable business memory

**Reuse:** append-only business events, decision log, organizational memory, entity relationships, customer activity, and audit trails.

**Deliver:**
- A linked history for key business entities (customer, deal, invoice, project, task, meeting, supplier).
- Decision records with rationale, owner, date, related entities, and outcome when available.
- Searchable operating procedures and reusable templates with ownership and revision history.
- Event provenance and source links; distinguish verified facts from estimates and recommendations.

**Acceptance:**
- Memory is tenant-scoped and respects source-record permissions.
- Corrections and superseded procedures remain traceable; history is not silently rewritten.
- AI answers link back to authorized evidence and identify uncertainty.
- Sensitive HR, payroll, finance, and customer information is not exposed through broad memory search.

### P1 — Recurring-revenue foundations for customers

**Reuse:** existing invoices, customers, contracts/subscriptions where supported, payment records, pricing/entitlement boundaries, and renewal events.

**Deliver:**
- Identify and report repeat contracts, retainers, subscriptions, and scheduled invoices only where a complete supported lifecycle exists.
- Renewal/expiry ownership and reminders.
- Revenue visibility that separates contracted, invoiced, collected, and at-risk amounts.
- A clear customer-facing repeat-business workflow that does not imply payment processing exists when it does not.

**Acceptance:**
- Recurrence schedule, currency, customer, owner, start/end dates, cancellation/effective date, and status are explicit.
- Generated invoices are idempotent and auditable.
- Customer billing and Avenize plan billing remain separate.
- No automatic charge, payment-provider change, refund, or live transaction is enabled without explicit authorization and payment certification.

## Post-Ads: compounding intelligence

1. **Autonomous leverage:** multi-step AI execution, agent coordination, capacity optimisation, and approved cross-module orchestration.
2. **Predictive capital intelligence:** cash forecasting, working-capital scenarios, capital allocation, demand prediction, and project margin once source costs are reliable.
3. **Institutional intelligence:** permission-aware semantic search, business knowledge graph, decision recall, and validated lessons learned.
4. **Adaptive command centre:** role-aware conversational operations, contextual dashboards, and workflow personalisation.
5. **Revenue intelligence:** retention cohorts, churn risk, customer lifetime value, contract profitability, expansion opportunities, and revenue concentration analysis.

Post-Ads features must be evidence-led. Predictions require historical coverage, confidence, validation, and an explicit insufficient-data state.

## Avenize's own operating scorecard

Avenize should use the same doctrine internally:

| Principle | Company measures |
|---|---|
| Leverage | Revenue and gross profit per employee; support effort per active customer; automation success and exception rate |
| Capital velocity | CAC payback; cash runway; billing-to-collection time; receivables ageing |
| Durability | Retention; incident recurrence; documented critical processes; recovery-test evidence |
| Simplicity | Time-to-first-value; activation completion; workflow steps; support contacts caused by UX friction |
| Recurring revenue | MRR/ARR; gross and net revenue retention; churn; expansion; subscription gross margin |

Do not publish target numbers until the source, denominator, cohort, time window, and measurement owner are agreed.

## Delivery protocol

For every capability, use the ASD-STE100 plain-language discipline and the following continuous workflow:

1. Inspect existing code, schema, policies, events, metrics, tests, and current candidate overlaps.
2. Reuse or repair the canonical implementation. Do not add a duplicate entity, event bus, metric formula, or workflow engine.
3. Implement the smallest complete user lifecycle.
4. Add unit, integration, tenant-isolation, role, replay/idempotency, and UI regression tests proportional to risk.
5. Run exact-branch checks and record exact SHA, commands, results, and any environment limitation.
6. Continue to the next resolvable item. Keep unresolved runtime or independent-review blockers explicit.
7. Keep this branch isolated. Do not merge to main, apply production migrations, deploy, change billing, or run live payments.

## Completion definition

A principle is not complete because its heading, page, schema, or mockup exists. It is complete only when the intended user can perform the full workflow, the data is correct and tenant-safe, failure/retry paths work, the outcome is measurable, and exact-candidate verification is recorded.


## Implementation update — 2026-11-19

The recurring-revenue workflow now has a first operational surface:

- The existing Customer Success page is registered at `/app/customer-success` and uses the existing CRM module access guard.
- The recurring-revenue principle links to that workspace.
- The workspace shows an upcoming-renewal queue (next 45 days) with customer, renewal date, health status, owner, and a direct review action.
- The workspace counts overdue scheduled customer follow-ups.
- Renewal windows use local calendar days. Date selection and overdue-follow-up logic are isolated in `src/lib/customerSuccess.ts` and have focused Vitest coverage.

This is a renewal-management foundation. It is NOT a recurring-revenue or retention metric.

### Data-integrity limitation

The base invoice schema uses `client_name` / `client_email`; migration `20261119230000_invoice_contact_identity.sql` now adds nullable `invoices.contact_id` with a same-business composite foreign key. Existing invoices remain unlinked; no name/email-based backfill is allowed. The legacy legal-contract schema still stores a free-text `counterparty`, but migration `20261119234000_legal_contract_contact_identity.sql` adds optional `legal_contracts.contact_id` with a same-business composite foreign key; no legacy counterparty text is auto-matched. The Legal workspace now offers an optional CRM contact selector, explicitly scopes contract/contact/case/obligation reads to the active business, suppresses stale tenant responses, and shows a retry state on read failure. The database attack suite includes a same-business contract fixture and a cross-business contract/contact rejection assertion. These SQL changes remain unexecuted until PostgreSQL replay and the database suite run. A same-business invoice/contact positive fixture and cross-business rejection assertion were added to `tests/database/04_rls_attack_suite.sql`, but the SQL suite and migration replay have not yet run. The suite now also calls `create_invoice_for_contact` as Business A while supplying Business B's contact, requires `CONTACT_NOT_FOUND`, and verifies that the rejected request created no invoice. This behavioral SQL assertion is committed but has not been executed. Added `create_invoice_for_contact` in `20261119233000_create_invoice_for_contact.sql`. It validates the selected contact against the caller's business, invokes the canonical server-derived invoice RPC, and links the contact in the same transaction. It also passes the authenticated staff ID from `get_current_staff()` to the canonical RPC, not the caller-supplied staff ID; `tests/database/05_redteam_hardening.sql` now checks this attribution guard. The Finance invoice form now offers an optional CRM Contact selector and calls this wrapper. Legacy callers and automation paths that still use `create_invoice` can continue to create unlinked invoices; those records must not be attributed to a contact by name/email. Recurring revenue and retention remain unmeasured until all relevant invoice/contract lifecycle paths and historical data are reconciled and governed metrics are verified. The Finance workspace also clears invoice, payment, and contact data on business changes and rejects stale asynchronous responses before accepting a load. Its tenant-change layout effect clears prior-tenant data before paint and closes invoice/payment dialogs. Invoice creation captures the initiating business and request generation, filters the created-invoice read by both invoice ID and business ID, and discards stale responses after a tenant switch. Payment recording verifies the selected invoice belongs to the initiating business and discards stale responses before updating the UI. Authenticated Playwright coverage now asserts that the Finance invoice form exposes the optional CRM contact selector; this test has not yet been executed. Source review found that the original contacts table had a primary key on `id` but no composite unique key on `(business_id,id)`. Both the invoice and legal migrations now create the idempotent `contacts_business_id_id_uidx` unique index before adding their composite foreign keys. This prerequisite is source-reviewed but still requires PostgreSQL replay.

### Exact-candidate verification

- Latest code-bearing candidate at this update: `ba1ff04f469975627f7122fb271515861e1f1b7f`.
- Source readback confirms the helper, unit tests, Customer Success route, renewal queue, overdue-follow-up count, and recurring-principle navigation.
- The candidate's three GitHub Actions workflows completed with failure conclusions. The returned jobs contain `steps: null` and no logs URL, so the failure cause is not established.
- No successful TypeScript, Vitest, lint, build, browser, tenant-isolation, or independent-review result is claimed.
- Keep the pull request in draft until exact-SHA checks pass and an independent reviewer records a decision.


### Durable business memory workflow

The Organizational Memory workspace now reads three existing sources in the active business context:

- Active lessons from `organizational_memory`, with an explicit `business_id` filter.
- Recent decisions from `decisions`, with an explicit `business_id` filter.
- Recent business history from the existing `fetchBusinessEvents` helper and `business_events` event bus.

The history view shows event type, entity type, source, and date. It does not expose raw event payloads in this general-purpose memory view. Mark-applied updates also include both the memory row ID and business ID. Query failures are surfaced instead of being silently represented as an empty history.

Memory coverage and decision-outcome rates remain unmeasured. This work reuses the existing event bus and memory tables; it does not create a second activity timeline or memory store.

### Historical tenant-link audit before constraint validation

The composite identity constraints are intentionally `NOT VALID`: PostgreSQL enforces new and updated links, but existing rows still require a separate audit. Added `scripts/audits/customer_identity_tenant_link_audit.sql` as a read-only pre-validation report. It checks invoice/contact, legal-contract/contact, Customer Success account/contact and owner, and Customer Success action/account and owner relationships. It reports counts only and does not expose customer names, email addresses, or contract text. Run it after the identity migrations and before any future `VALIDATE CONSTRAINT` migration. Every relationship must report zero violations; nonzero results require a separately reviewed reconciliation plan. The audit script has not been executed, and no constraint has been validated or applied to production.

### Invoice identity and staff-attribution regression

The database attack suite now includes both negative and positive contact-aware invoice RPC cases. The negative case calls the RPC as Business A with Business B's contact and requires a `CONTACT_NOT_FOUND` result with no invoice created. The positive case calls as Business A with a valid Business A contact but deliberately supplies Business B's staff ID in the legacy staff parameter; it requires the saved invoice to use the authenticated Business A staff ID and the selected Business A contact ID. This is a committed regression assertion only; the SQL suite has not been executed.

### Campaign-send security gate alignment

The exact-head Cloudflare build log showed that `security:all` stopped at `audit-campaign-send.mjs`. The edge function already uses bounded strict JSON parsing, rejects fields outside `campaignId` and the selected `business_id`, resolves the caller's accessible business and staff membership through the shared server-side resolver, and checks the resolved role before reading a campaign. The audit expected an older direct staff query and did not allow the explicit business selector. Updated the audit to assert the actual shared resolver contract, its accessible-business RPC, active staff flags, the role gate, and existing atomic/event-specific delivery controls. Source readback matched all 12 focused assertions. This is source-level verification; the Node security audit and complete build have not yet been executed successfully.

### Existing legal contract CRM relationship management

Legal now supports changing or clearing the optional CRM contact on an existing contract, not only selecting a contact at creation. Each update filters by both contract ID and its stored business ID, uses only contacts loaded for the active business, disables the selector while saving, restores the previous selection on error, and refreshes the list after success. No contract counterparty text is used to infer a CRM identity. Browser and database tests have not been run.


## Recurring-revenue coverage boundary

- Finance can create an invoice with an explicit CRM contact ID through `create_invoice_for_contact`. Legal contracts can also link, change, or clear an explicit CRM contact ID. These links use stable IDs and same-business constraints; they do not infer identity from names or email addresses.
- The seeded automation action registry contains a legacy `create_invoice` label, but the current Automations UI does not offer that action and `execute-automation` does not dispatch it. Do not describe invoice creation by automation as a supported workflow. Do not use this registry row as evidence of recurring-revenue automation.
- A future automation invoice action requires a dedicated service-side RPC. It must derive business and creator identity from an enabled automation, enforce tenant scope, use a stable event idempotency key, validate any CRM contact against that business, calculate invoice totals on the server, and use the canonical invoice ledger. Do not call the authenticated-user invoice wrapper with service-role credentials.
- Recurring revenue and retention remain unmeasured. Contact linkage is a foundation only. A governed metric requires coverage of invoice and contract lifecycle paths, payment/refund/credit-note handling, multi-currency treatment, historical reconciliation, and a tested definition of recurring revenue and retention.


### Intelligence RPC final ACL and search-path hardening

- Follow-up inspection of the final migration chain corrected an earlier source-review conclusion: `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` already injects `assert_business_access(p_business_id)` into the canonical tenant-scoped SECURITY DEFINER functions. The earlier statement that `risk_anomaly_intelligence` had no final-chain membership guard was incorrect; the timestamped experimental migration was removed.
- The remaining hardening target is the final function configuration after all late definitions and the 998 blanket grant: default-PUBLIC execution and unpinned search paths.
- Added a final-order migration, `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_intelligence_rpc_acl_search_path.sql`. It does not redefine function bodies. It pins the search path, revokes EXECUTE from PUBLIC and anon, and grants authenticated/service_role access for 11 tenant-guarded Intelligence RPCs.
- The final migration asserts that every target function exists, anon cannot execute it, authenticated can execute it, and the pinned search path is present.
- Extended `tests/database/04_rls_attack_suite.sql` with cross-business denial and same-business positive controls for all 11 RPCs, plus anonymous EXECUTE checks.
- Source readback confirms the final-order migration and all 11 RPC test cases. The Business A positive control uses the seeded staff row ID (not the auth user ID). PostgreSQL replay and the SQL attack suite have NOT been run. No database changes have been applied.
- Latest branch head at this documentation update: `834cd7a5e5b259fec21953472380014403c8c72e` (120 commits ahead, 0 behind; 25 changed files).


### Customer invoice refund lifecycle boundary

- Source inspection found `payment_refunds` in `040_payments_email_whatsapp.sql`, but the table has no `business_id`, no business-scoped RLS policy, and no frontend or Edge Function caller in the current repository. RLS is enabled, so the table is not a usable customer-facing refund workflow.
- A refund-shaped analytics read in the legacy intelligence SQL is not a refund processing path. It does not create, authorize, submit, reconcile, or settle a refund.
- Do not count the Avenize SaaS subscription refund flow as a customer's own invoice refund capability. They are separate ledgers and different money flows.
- Customer invoice refunds remain unsupported until a tenant-scoped refund ledger, server-authorized refund command, provider idempotency/reconciliation, invoice/payment balance adjustments, audit trail, and UI journey exist and pass database/browser tests.
- No refund was initiated and no production financial record was changed.
