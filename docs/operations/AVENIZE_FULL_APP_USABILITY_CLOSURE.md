# AVENIZE FULL-APP USABILITY CLOSURE

**Status:** Active execution contract
**Date:** 2026-09-24
**Purpose:** Make the whole Avenize application usable end-to-end across UI/UX, operational behavior, and data/schema integrity.

This document is an execution gate, not a feature wishlist. Existing canonical systems must be repaired and composed; do not rebuild parallel systems.

## 1. Definition of usable

A surface is usable only when all of these are true:
1. A real user can discover the surface from the appropriate context.
2. The primary business object and its relationships are understandable.
3. The main action is obvious and reachable on mobile and desktop.
4. Loading, success, error, and empty states are explicit.
5. Create → operate → change → fail → recover → complete/expire → archive/retire paths exist where applicable.
6. Authorization is enforced by Postgres/RLS; UI gates are not security.
7. Data is persisted to the canonical schema and reflected back in the UI.
8. Important writes create the required audit/event evidence.
9. Errors are recoverable and never strand the user.
10. The journey reaches a business outcome, not merely a screen.
11. The surface uses the Avenize design constitution and canonical components.
12. The behavior is testable with an executable acceptance case.

## 2. Three-plane audit

Every route/module/object is audited simultaneously across:

### A. Experience plane
- information architecture and navigation
- object-first hierarchy
- mobile-first interaction
- forms and validation
- discoverability
- contextual next actions
- loading/success/error/empty states
- motion and feedback
- accessibility
- responsive layout
- copy and terminology
- no dead ends, fake buttons, placeholder data, or misleading states

### B. Operational plane
- create/read/update/archive/retire
- ownership and assignment
- approvals and reversals
- notifications
- scheduled/background behavior
- integrations
- permissions
- retries/recovery
- concurrency/idempotency
- audit trail
- failure handling
- staff/user lifecycle
- documents/attachments/recordings continuity
- subscription/entitlement behavior

### C. Schema/architecture plane
- canonical table/RPC/component ownership
- foreign-key/reference integrity
- RLS policy correctness
- SECURITY DEFINER membership guards
- state-machine validity
- indexes and query performance
- migration reproducibility
- generated contract consistency
- event/telemetry contracts
- storage access rules
- cross-tenant isolation
- retirement/deprecation correctness

## 3. Object lifecycle rule

For every business object, document and test:

Discover → Create → View → Operate → Change → Assign → Approve (if applicable) → Fail → Recover → Complete → Expire/Cancel → Archive/Retire → Audit

If a lifecycle stage is not applicable, record why. Do not silently omit it.

## 4. Relationship continuity

Business relationships must remain visible and operational. Examples:
- Lead → Request → Quote → Accepted Quote → Order → Revenue
- Meeting → Recording → Transcript → Decisions → Actions → CRM/work
- Person → Responsibilities → Documents → Activity → Historical attribution
- Staff departure → successor transfer → access removal → preserved history
- Customer → portal → request → work → communication → payment
- Task → dependency → assignee → completion → audit

A record may change operational ownership without losing historical authorship.

## 5. UI/UX closure rules

Apply the design constitution globally:
- Forest-green-led Avenize tokens, warm parchment surfaces and semantic accents.
- Fraunces / Newsreader display, Plus Jakarta Sans / Inter product UI, and JetBrains Mono numeric metadata (font assets remain a verification prerequisite).
- Lowercase text-only `avenize` wordmark; no geometric logo or icon.
- No AI-themed visual treatment.
- Object-first cards and detail views.
- Purposeful motion only.
- Mobile is a first-class layout, not a squeezed desktop.
- Every async interaction has all four states.
- Buttons must either work or not be presented.
- Every successful action shows the resulting state or next useful action.
- Errors state what happened and what the user can do next.
- Empty states explain why the area is empty and provide the first useful action.
- No route may end in a dead-end decision card.
- Avoid dashboard decoration that does not lead to an action or understanding.

## 6. Operational closure rules

No module is considered complete merely because its page renders.

For each capability, verify:
- frontend action
- RPC/API/function
- authorization
- database write/read
- state transition
- event/audit emission
- notification where required
- failure path
- retry/recovery
- idempotency where repeated requests are possible
- related-object propagation
- downstream UI refresh
- historical preservation
- retirement/deletion semantics

## 7. Schema closure rules

Run a schema-wide relationship audit for:
- staff/user references
- ownership/assignee fields
- approval fields
- creator/author fields
- delegation fields
- future event ownership
- workflow ownership
- document ownership
- recording/transcript ownership
- notification routing
- scheduled job ownership
- integration credentials/configuration
- subscription/entitlement references

Classify each reference:
**HISTORICAL / ACTIVE-TRANSFER / ACTIVE-CLONE / IDENTITY / CONFIGURATION / PUBLIC-TOKEN / UNKNOWN**

Every UNKNOWN reference is a closure item.

## 8. Security closure

Historical Supabase advisor snapshot from 2026-09-24 showed outstanding findings, including:
- 27 RLS-enabled tables with no policies
- 1 mutable function search_path finding
- 17 anonymous-executable SECURITY DEFINER functions
- 324 authenticated-executable SECURITY DEFINER functions
- additional policy/performance findings

These findings are a historical snapshot and must be re-run against the current project before remediation decisions. Triage by intended exposure, not blindly remove public boundaries. Public token endpoints may be intentional; sensitive functions must fail closed and verify membership/authorization. Each remediation must be tested after change.

## 9. Route closure

Audit every declared route in src/App.tsx and every navigation destination.

For each route record:
- owner/domain
- access requirement
- module entitlement
- data dependencies
- primary object
- primary action
- empty state
- error state
- loading state
- mobile behavior
- downstream outcome
- test status

A route that exists but cannot complete its intended business journey is **PARTIAL**, not COMPLETE.

## 10. Canonical domains

Close the app by domain rather than by random pages:
1. Identity / Auth / Membership
2. Onboarding / Organization / Subsidiaries
3. Home / Business Brain / Intelligence
4. CRM / Leads / Demand / Quotes / Orders / Revenue
5. Work / Projects / Tasks / Operations
6. People / HR / Attendance / Leave / Payroll / Recruitment
7. Finance / Cash Flow / Accounting / Expenses / Budgets
8. Documents / Signatures / Files / Knowledge
9. Meetings / Capture / Recordings / Transcripts / Actions
10. Communication / Chat / Notifications / Customer Portal
11. Assets / Inventory / Logistics / Field Work
12. Governance / Approvals / Risk / Legal / Audit
13. Automations / Integrations / Webhooks
14. Analytics / Reports / Discovery
15. Billing / Pricing / Entitlements
16. Platform Operations / Observability

## 11. Acceptance evidence

For every closure item, record:
- status: IMPLEMENTED / FIXED / DISCOVERED / REMAINING / BLOCKED / TESTED / PRODUCTION VERIFIED
- exact file/RPC/table/route
- test command or query
- result
- commit/PR
- production evidence where available

Never promote IMPLEMENTED to VERIFIED without execution evidence.

## 12. Execution order

### Phase 1 — Inventory
Build the route × domain × object × lifecycle matrix and identify dead ends, broken actions, schema mismatches and missing states.

### Phase 2 — Critical user journeys
Close:
signup → onboarding → workspace → first useful action
dashboard → action → outcome
lead → quote → order → revenue
meeting → capture → action → CRM/work
staff → assignment → offboarding → continuity
document → share/sign → completion
payment → verified transaction → entitlement
notification → destination → action

### Phase 3 — Systemic UX
Apply canonical states, mobile behavior, accessibility, motion, navigation and object relationships across all domains.

### Phase 4 — Operational integrity
Close retries, idempotency, background jobs, approvals, notifications, ownership transfer, archival and recovery.

### Phase 5 — Schema/security
Reconcile migrations, staff references, RLS, SECURITY DEFINER exposure, indexes, state machines and generated contract.

### Phase 6 — Verification
Run unit, database, contract, security, browser, accessibility, mobile and production gates. Do not declare the app production-ready until evidence exists.

## 13. Hard stop conditions

The closure cannot be called complete while any of these remain unresolved:
- a core route dead-ends
- a core action is visually available but operationally broken
- an active user can bypass authorization
- an inactive/deactivated user retains workspace access
- a critical write is not persisted or auditable
- historical records are lost during lifecycle operations
- payment state is trusted from the browser
- schema/migration drift exists
- a critical error has no recovery path
- production deployment is unverified
- native release claims lack real artifacts/device evidence

## 14. Final product standard

The target is not “all pages exist.”

The target is:

**A person can enter Avenize, understand what matters, act on it, see what changed, recover when something goes wrong, and trust that the business record remains coherent afterward.**

That is the usability bar for the whole product.