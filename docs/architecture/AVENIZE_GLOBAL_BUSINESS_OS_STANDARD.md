# Avenize Global Business OS Standard

## Purpose

This is the release standard for Avenize as a full global Business Operating System. A feature is not considered complete because a page exists. It is complete only when its data model, authorization, UI journey, state transitions, cross-module relationships, auditability, automation and business outcome are operational.

## Required operating domains

1. Finance: accounting/GL, AR, AP, cash/bank, budgeting, cost centres, tax/localization, fixed assets/depreciation.
2. People: employee lifecycle, attendance, leave, time, performance, learning and payroll.
3. Sales: CRM, leads, pipeline, requests, quotes, orders, customer success, renewals and expansion.
4. Operations: projects, tasks, milestones, delivery, service/support, SLA and resource capacity.
5. Procurement: vendors, requisitions, approvals, RFQ, purchase orders, receipts, bills and payment.
6. Inventory & assets: products, warehouses, locations, stock ledger, reservations, transfers, operational assets and maintenance.
7. Marketing: acquisition, campaigns, content, lead capture, attribution, automation and ROI.
8. Contracts & knowledge: contracts, signatures, obligations, renewals, documents, SOPs, policies and organizational memory.
9. Governance: approvals, delegation, segregation of duties, risk, compliance, incidents and audit evidence.
10. Strategy: objectives, OKRs, initiatives, owners, reviews and strategic alignment.
11. Intelligence: governed metrics, KPI freshness, diagnosis, forecasting, business graph, recommendations and outcome learning.
12. Automation: universal event bus and cross-module workflow engine with retries, approvals and audit history.
13. AI execution: grounded intent capture, analysis, recommendation, consequential-action confirmation and learning loop.
14. Communications: chat, meetings, comments, notifications and customer communication attached to business records.
15. Platform: identity, MFA, SSO, RBAC/RLS, multi-company/subsidiaries, integrations/API, imports/exports, observability and data quality.

## Non-negotiable completion rule

Every domain must participate in the same business graph. Core transaction chains are:

**Lead → Deal → Quote → Order → Delivery → Invoice → Payment → Ledger → Revenue → Customer Success**

**Need → Requisition → Approval → Purchase Order → Receipt → Vendor Bill → Payment → Ledger**

**Employee → Time/Leave → Payroll → Liability → Payment → Ledger**

**Project → Work → Resource → Cost → Delivery → Invoice → Margin**

**Business Event → Workflow → Action → Outcome → Metric → Diagnosis → Next Best Action**

## Existing Avenize principle

Do not create parallel systems merely to satisfy this checklist. Compose on canonical tables, RPCs, the event bus, business graph, governed metrics and existing module surfaces. Preserve RLS as the authorization boundary, idempotent migrations, honest data states and the Journey Rule.

## Definition of done

A component is green only when:

- schema exists and is migration-chain safe;
- RLS/permissions are enforced server-side;
- UI entry point and responsive journey exist;
- state transitions reject invalid writes;
- canonical events are emitted where business state changes;
- relationships are represented in the business graph;
- downstream financial/operational effects are posted where applicable;
- automation can react to the event where applicable;
- audit history exists;
- empty, stale and unavailable states are explicit;
- tests cover the business outcome, not only rendering;
- production contract and live journey verification pass.

## Current implementation direction

The repository already contains substantial coverage across accounting, payroll, procurement, inventory/assets, CRM/quotes/orders, projects, support, marketing, contracts/documents, risk/compliance, business intelligence, business graph, AI/Sarah, multi-company foundations, integrations and customer success/capacity planning. The closure work therefore prioritizes integration, canonicalization, cross-module transaction chains and executable journey verification over duplicating modules.
