# Avenize Capability Consolidation & Reference-Repo Implementation Plan

**Status:** Architecture and repository-grounded planning artifact. This is not proof that each screen, workflow, migration, RLS policy, integration, or production path works.
**Branch:** `feat/all-user-experience-coverage`
**Companion:** `docs/ALL_USER_TOOL_COVERAGE.md`
**Purpose:** Consolidate the lessons from ERPNext, Odoo, Twenty, Plane, and Frappe HRMS with Avenize's existing product surface; identify what to reuse, connect, verify, and only then build.

## 1. Product decision

Avenize should be one Business Operating System with role-aware workspaces—not a collection of disconnected mini-apps. The source of truth remains Avenize's existing operational tables and workflows. Do not import another product's database schema or create duplicate tables just because a reference product has a feature.

The implementation unit is a **business capability + complete lifecycle**:
- discoverable navigation and a plain-language entry point;
- correct role and record-level authorization;
- create/read/update/archive paths with validation;
- durable persistence and retrieval;
- workflow states, assignment, approvals, and notifications where relevant;
- reports and exports that use the same governed definitions;
- audit trail, empty/error/loading states, and responsive UX;
- automated tests including cross-business negative cases.

## 2. What to learn from each reference repository

| Reference | Borrow the capability pattern | Do not do |
|---|---|---|
| [ERPNext](https://github.com/frappe/erpnext) | End-to-end ERP lifecycle thinking: buying, stock, selling, accounting, assets, projects, people; documents move through explicit states and leave traceable records. | Import ERPNext wholesale or duplicate Avenize entities and ledgers. |
| [Odoo](https://github.com/odoo/odoo) | Cross-app continuity: CRM → quotation/order → delivery/invoice → payment; configurable approvals and activities across modules. | Add menus/modules without shared records, access rules, and lifecycle hand-offs. |
| [Twenty CRM](https://github.com/twentyhq/twenty) | Relationship-centric CRM: people and organizations, activities, ownership, notes, tasks, timelines, saved views and extensible fields. | Treat CRM as a list of contacts/deals without activity history and follow-through. |
| [Plane](https://github.com/makeplane/plane) | Work execution: issues/tasks, projects, cycles/roadmaps, status, assignees, priorities, views, and progress. | Build a second task/project engine alongside Avenize's existing one. |
| [Frappe HRMS](https://github.com/frappe/hrms) | Employee lifecycle: employee records, attendance, leave, shifts, expense claims, payroll, performance and self-service. | Expose HR/private employee data to managers or coworkers without field- and record-level policy. |

These repositories are reference patterns, not a license to copy their code or assume their current implementations are identical to the summaries above. If code is reused later, review license, provenance, dependencies, security and maintenance first.

## 3. Avenize already has a broad surface — verify completion, do not presume absence

Repository evidence at the inspected baseline includes routes or schema/docs for CRM (contacts, leads, deals), invoices/payments/expenses/accounts/journal entries/budgets/payroll, projects/tasks/time tracking, HR/attendance/leave, inventory/stock movements, vendors/purchase orders/procurement/RFQs, assets, approvals/requisitions, documents/knowledge/signatures, support tickets/client portal, campaigns/chat/announcements, reports, legal, and business intelligence (events, metrics, data quality, health, recommendations, OKRs, risk register, monthly review).

Relevant architecture documents include:
- `BUSINESS_DATA_MODEL.md` — canonical entities; explicitly says reuse existing tables.
- `METRIC_DICTIONARY.md` — governed metrics and insufficient-data thresholds.
- `BUSINESS_EVENT_CATALOG.md` — canonical event bus.
- `DATA_QUALITY_MODEL.md` — data-quality findings and remediation.
- `INTELLIGENCE_ROADMAP.md` and `AVENIZE_INTELLIGENCE_ARCHITECTURE.md` — describe metrics, data quality, health, recommendations, OKRs, risk register and scheduled refresh as implemented at the documented baseline.

**Important reconciliation:** Older analysis notes have described parts of intelligence as dormant, while the newer roadmap describes those foundations as done. Do not repeat either status as current fact until checked against the current default branch, migration inventory, live database, callers, scheduled jobs and real UI. Documentation/schema presence is not proof of a working end-to-end capability.

## 4. Consolidated capability map

| Capability family | What a complete product must provide | Consolidation / implementation direction | Priority |
|---|---|---|---|
| 1. Identity, company and access | Sign-in, membership, multiple company/workspace context, roles, functional roles, record/field scopes, invitations, offboarding, audit | Treat `business_id`, current staff membership, RLS and server-side authorization as one trust boundary. Audit every route, RPC, edge function, export and background job. | P0 |
| 2. Role-based home and work inbox | My Day, assigned work, approvals awaiting me, overdue tasks, customer follow-ups, leave requests, alerts, recent records | Build one role-aware landing/inbox from existing tasks, approvals, tickets, notifications and assignments; link each item to its real action. Do not create a shadow task system. | P1 |
| 3. CRM and revenue lifecycle | Lead intake → contact/org → deal stages → activities/follow-ups → quote/proposal → win/loss → hand-off to delivery and invoicing | Use Twenty's relationship and activity patterns; connect existing contacts/leads/deals/tasks/invoices. Audit timeline completeness, ownership, duplicate prevention and conversion paths. | P1 |
| 4. Work and delivery | Projects, tasks/subtasks, owners, priorities, due dates, dependencies, time, milestones, comments/files, recurring work, progress views | Use Plane's execution patterns; consolidate on existing projects/tasks/time records. Ensure managers see team scope and employees see assigned/authorized work. | P1 |
| 5. Finance and accounting | Invoices, receipts/payments, expenses, chart of accounts, journal entries, reconciliation, budgets, cash position, receivables/payables, close/audit trail | Follow ERPNext/Odoo lifecycle discipline. Verify double-entry invariants, source-to-ledger links, currency/rounding, reversals and reconciliation. Avoid separate dashboard formulas. | P0/P1 |
| 6. People and employee self-service | Employee lifecycle, attendance, shifts, clock-in/out, leave, expense claims, payroll, performance, onboarding/offboarding, manager approvals | Use Frappe HRMS patterns; connect existing HR/time/approval flows. Verify eligibility, time-zone/pay-period rules, status transitions, privacy, and the clock-out edge cases. | P1 |
| 7. Procurement and supplier lifecycle | Request → approval → RFQ/quote comparison → PO → receipt → stock movement → supplier invoice → payment → ledger reconciliation | Consolidate requisitions, procurement/RFQ, vendors, POs, receipt/stock movement and finance. Pick one authoritative stock ledger and document the hand-off contract. | P1 |
| 8. Inventory, assets and services | Item catalogue, locations, on-hand/reserved stock, reorder rules, adjustments/transfers, valuation, asset assignment, depreciation/maintenance where supported | Use ERPNext's stock/asset lifecycle as a reference; verify whether parallel stock models exist and select one canonical authority before extending features. | P1 |
| 9. Customer support and retention | Ticket intake, account/contact link, owner, priority, SLA, escalation, resolution, feedback, repeat issue/renewal tracking | Reuse tickets, CRM relationships, tasks and notifications. Make ticket state transitions, SLA timers, assignment and customer visibility real end-to-end. | P1/P2 |
| 10. Marketing and growth | Campaigns, lead sources, attribution, audience/consent, landing-page conversion, lifecycle follow-ups and ROI | Reuse campaigns/CRM/attribution records; define event provenance and consent. Report spend and conversions only when data is actually captured and linked. | P2 |
| 11. Documents, knowledge and collaboration | Searchable documents, versioning, permissions, links to records, comments, signatures, announcements, discussions and organizational knowledge | Connect documents/knowledge/chat/announcements to canonical entities; check access inheritance, version history, retention and searchable metadata. | P2 |
| 12. Approvals and automation | Configurable approval routes, thresholds, delegates, escalation, audit history, idempotent automation, failure/retry visibility | One workflow/state-transition pattern should serve expenses, leave, requisitions, POs and other requests. Never let a UI-only approval bypass server validation. | P1 |
| 13. Reporting, metrics and data quality | Role-scoped reports, shared definitions, filters, saved views, drill-down, exports, freshness, provenance, data-quality remediation and insufficient-data states | Use `METRIC_DICTIONARY.md` as the intended registry. Audit all report pages for duplicate calculations, row scope, filters, exports and metric consistency. Verify documented engine is live and called. | P0/P1 |
| 14. Business intelligence and risk | Health, recommendations with evidence, objectives/OKRs, risk register, outcomes, monthly review, explainable alerts | Reuse event bus, metrics, data-quality and claims infrastructure where proven. Keep recommendations evidence-backed, advisory and linked to real actions; measure outcomes. | P1/P2 |
| 15. Compliance, contracts and controls | Contract/obligation owner, renewal/expiry, regulatory deadlines, risk/incident register, evidence, remediation and audit log | Connect legal/documents/tasks/approvals/notifications/reports; do not add a new compliance database until the canonical model is mapped. | P2 |
| 16. External collaboration and client portal | Customer-specific status, documents, requests, support, approvals/sign-off and invoices without exposing internal records | Reuse portal/ticket/CRM/invoice entities but enforce customer identity and per-record authorization separately from staff roles. | P2 |
| 17. Search, integrations and data import/export | Global search, import validation, dedupe, export controls, webhooks/API, integration status, retry logs and audit | Standardize a searchable record index and integration contract; imports must validate tenant ownership and avoid duplicate writes. | P1/P2 |
| 18. Localization and organization settings | Country, locale, language, timezone, currency, tax configuration, fiscal periods, numbering, working calendar and regional policies | No generic Nigeria/NGN assumption. Separate display currency from transaction/base currency and define rounding and FX provenance. | P1 |
| 19. Product operations and observability | Clear error states, auditability, background-job status, retry/recovery, feature flags, health checks, accessible/mobile UX | Add telemetry for critical user journeys and jobs; failures must be visible and recoverable without breaking core operations. | P0/P1 |
| 20. Avenize Pulse / external market intelligence | Dated/source-linked FX, macro and sector data, methodology, coverage, confidence, comparisons and explicit evidence gaps | Keep separate from internal-company facts; show source/date/methodology and “insufficient evidence” when unavailable. Do not fabricate forecasts, market sizes or returns. | P2, gated |

Priority legend: **P0** means security, financial integrity, and release-blocking correctness; **P1** means core product completeness and cross-role usability; **P2** means valuable expansion after the foundations and critical workflows are verified. This is an order of work, not a claim that all P0/P1 rows are currently broken.

## 5. Cross-cutting foundations that are more important than adding another vertical

1. **Canonical entities and state machines:** one authoritative table/model per business concept; explicit valid transitions; idempotent writes; no parallel task, contact, stock or metric system.
2. **Authorization matrix:** role × tool × record relationship × action, enforced in database/server—not merely hidden navigation.
3. **Lifecycle integration:** every hand-off carries stable IDs and audit events (e.g., deal → project/task → invoice → payment → report).
4. **Unified activity/event trail:** who did what, to which record, when, through which source; events should support audit and refresh without becoming a competing source of truth.
5. **Metric governance:** one definition per metric; source tables, currency, period, freshness, minimum sample, formula, owner, and drill-down; all dashboards/reports consume it.
6. **Notification/work routing:** actionable, deduplicated, tenant-safe, role-aware; supports read/unread, snooze/dismiss where appropriate, retry and escalation.
7. **Common UX contract:** consistent create/edit/detail pages, save feedback, loading/empty/error states, search/filter/pagination, keyboard/mobile access, confirmation for destructive actions, and plain-language labels.
8. **Audit and recovery:** immutable financial/audit events, reversible corrections rather than destructive edits, safe retries, and traceable background failures.
9. **Localization:** locale/timezone/currency/tax configuration is explicit at company/transaction level.
10. **Evidence-first intelligence:** no invented values; show freshness and limitations; keep core operations functional if intelligence fails.

## 6. Implementation sequence

### Phase 0 — Establish the true baseline (do not skip)
- Pin the exact current default-branch SHA and current PR queue; compare this plan with open implementation work to avoid duplicates.
- Inventory routes, tool registry, permissions, functional-role configuration, tables, RLS policies, RPCs, edge functions, triggers, cron jobs, reports and tests.
- Compare migration files with the **live production-applied migration inventory**. Treat a file in Git as proposed, not deployed.
- Trace high-risk journeys through UI → API/RPC → database/RLS → event/notification → report/export.
- Resolve conflicting status docs; label each capability **working end-to-end / partial / UI-only / schema-only / duplicated / absent / unverified** with evidence.
- Produce a gap ledger with severity, affected roles, files/tables, owner, dependency, acceptance criteria and verification command.

### Phase 1 — Security and cross-role correctness
- Test owner/admin/manager/team lead/staff/HR/finance/sales/project/support/external-client personas.
- Include positive and negative tenant isolation tests for reads, inserts, updates, deletes, exports, RPCs, edge functions and background jobs.
- Verify sensitive fields (payroll, personal data, finance, contracts) are role- and relationship-scoped.
- Fix route, module, action and data-level authorization mismatches before broad UX changes.

### Phase 2 — Make existing work usable by every role
- Complete role-aware home / My Day / actionable inbox.
- Ensure every notification, approval, report drill-down, task, ticket and record opens the right authorized destination.
- Audit create/edit/save/reload flows and empty/error states for every existing module.
- Implement report scope and report export checks as a dedicated gate (related issue #480).

### Phase 3 — Complete core business lifecycles
- CRM → activity/follow-up → deal → delivery → invoice → payment.
- Request → approval → purchase order → receipt → stock movement → supplier bill/payment → reconciliation.
- Employee → attendance/leave/approval → payroll and offboarding, with privacy and pay-period checks.
- Task/project → time/cost → profitability reporting.
- Ticket → owner/SLA/escalation → resolution → feedback/retention.
- For each lifecycle, reuse canonical tables and event bus; add migrations only after a documented gap and migration compatibility review.

### Phase 4 — Consolidate intelligence and reporting
- Prove metrics engine, data-quality scanner, scheduled refresh, event handlers, business health, claims/recommendations, risk and MPR are deployed and invoked.
- Remove duplicated calculations only after parity tests show the canonical metric produces the same or intentionally corrected result.
- Ensure each report is role-scoped, filter-consistent, export-safe, explainable and displays freshness/insufficient data.
- Link recommendations to existing tasks/approvals and record outcomes.

### Phase 5 — Complete support, compliance, collaboration, integrations
- Finish ticket SLA/retention; contracts and obligations; document links and access; client portal boundaries; import/export and integration retry visibility.
- Add only the missing pieces confirmed by the Phase 0 gap ledger.

### Phase 6 — Market intelligence (Avenize Pulse)
- Separate external-source facts from internal business facts.
- Require source URL/provider, observation date, geography, currency/unit, methodology, update frequency and confidence.
- Show data gaps explicitly; gate comparisons on sufficient evidence; do not present unsupported investment advice or fabricated returns.

### Phase 7 — Release verification
- Run type-check, build, full unit/integration/RLS tests and the repository's local CI verification script.
- Run authenticated browser journeys for each critical persona and full revenue/finance/procurement/HR/support paths.
- Verify migrations and scheduled jobs in production, then verify Cloudflare-served release and Supabase production behavior.
- Run controlled payment/attribution verification as a separate final gate; never substitute a local test or GitHub green check for production proof.
- Publish a capability scorecard and evidence links. No “complete” status without a named test or direct production verification.

## 7. Minimum acceptance criteria for every capability

A capability cannot be marked complete unless:
- the correct users can find and use it in the interface;
- unauthorized users cannot access it by direct URL, API/RPC, export or manipulated record ID;
- writes persist and appear correctly after refresh/re-login;
- business transitions are validated server-side and leave an audit trail;
- linked records remain connected and reports reconcile to source records;
- empty, loading, validation, failure and retry states are handled;
- tests include normal, edge, permission-denied and cross-tenant cases;
- production deployment/migration state is verified separately from repository state.

## 8. Immediate work to execute

1. Use this plan and `docs/ALL_USER_TOOL_COVERAGE.md` as one source of workstream truth.
2. Refresh issue #480 with findings from a real report-scope trace.
3. Perform Phase 0 inventory against the current branch and live production, then attach the evidence-backed gap ledger.
4. Implement in dependency order; do not open one feature PR per reference repository.
5. Update this document as findings change, marking verified status with commit/migration/test evidence.

**Current evidence limitation:** This plan was assembled from repository documentation and targeted source searches at the inspected baseline. It does not claim a fresh production audit, a completed code change to application behavior, a passing test run, or a deployed release.
