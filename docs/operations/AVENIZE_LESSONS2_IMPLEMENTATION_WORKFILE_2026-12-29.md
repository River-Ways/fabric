# Building Avenize — Lessons 2 implementation workfile
**Control branch:** `lessons2/approval-event-workflow-integration-20261229`
**Base:** `4cb57c3b5933cc75264833ecca68be6af80de246` (`integration/avenize-master-workstream-20261228` at branch creation)
**Purpose:** Adapt proven external workspace patterns to Avenize's existing architecture. This is an implementation workfile, not a claim of completed verification or release.

## Operating rule
For each capability: (1) identify the user/business outcome, (2) map existing Avenize entry points and data contracts, (3) identify the exact gap, (4) adapt the smallest safe implementation, (5) add a negative control and tenant/security regression, (6) run exact-head checks, (7) independently validate. Do not create a parallel engine where Avenize already has a canonical one.

## Seven capability workstreams
| Order | Capability | Existing Avenize foundation | Next work |
|---:|---|---|---|
| 1 | Workflow and approval integration | `approvals`, `approval_actions`, `approval_templates`, `approval_rules`, `approval_requests` view, `enforce_approval`, `start_approval_protocol`, `avenize_workflow_executions`, `enqueue_avenize_workflow` | Repair active approval decision path; then connect approved decisions to durable workflows without duplicating engines. |
| 2 | Event reliability and traceability | `business_events`, `business_event_handlers`, `emit_business_event`, `process_business_event`, `avenize_workflow_executions` | Preserve advisory-lock/idempotency guard and extend journey tests to durable business outcomes, retry and replay. |
| 3 | Resource-level authorization | RLS, `get_current_staff()`, `has_business_role()`, tenant RPC guards, table ACL closures | Map user-facing resource actions to exact business + row ownership + role; test owner-in-A/ordinary-member-in-B and cross-business negatives. |
| 4 | Business intelligence and connected knowledge | `business_metrics`, analytics events, entity relationships, freshness views, knowledge/resource surfaces | Establish canonical source, freshness, lineage and access contracts before adding retrieval or summarization. |
| 5 | Capability and module contracts | Production contract generator, schema/RPC/trigger manifests, module registry and feature gates | Make module availability and required dependencies machine-checkable; distinguish installed, enabled, entitled and usable. |
| 6 | Governed AI actions | Sarah action runs/approvals, action protocol, capability authorities, guardrails and audit logs | Reuse server-side request → approval → execution → evidence lifecycle; never trust browser-supplied approval flags. |
| 7 | Cross-module business journeys | CRM, projects, finance, people, inventory, workflows, events and entity graph | Add self-isolating persisted-outcome tests that prove one business action creates the correct downstream state and no cross-tenant side effects. |

## P0 finding — active Approvals page writes are not atomic
Source inspection at the base SHA found:
- `src/pages/Approvals.tsx` reads the `approval_requests` view and performs decision writes from the browser.
- Approve path inserts `approval_actions` and then separately updates `approval_requests`; a failed update can leave an orphan approval action.
- Reject path updates `approval_requests` first and inserts `approval_actions` second; a failed audit insert leaves a rejected request without its decision record.
- The `approval_requests` view is defined in `supabase/migrations/20260903150000_production_contract_reconciliation.sql` as a security-barrier view joining `approvals` to `staff`. The view is not a suitable direct mutation boundary; the canonical write table is `public.approvals`.
- The database enforcement trigger in `supabase/migrations/070_enforcement_gate.sql` reads `approval_actions` before allowing a transition to approved. This is a useful backstop, but it does not make the separate browser requests atomic.
- `approval_actions` is the audit relation for `approvals` (FK `approval_actions.approval_id → approvals.id`). Do not write `approval_decisions` for this flow: that table belongs to the separate requisitions model and references `requisitions`.
- `src/lib/approvalWorkflow.ts` is not the active page write path; `Approvals.tsx` imports only its type and labels. Do not mistake a helper rewrite for repairing the active user journey.

### Required fix design
1. Add one authenticated, server-side `decide_approval(p_approval_id, p_action, p_comment)` transaction boundary.
2. Resolve actor from `auth.uid()` and the exact `get_current_staff()` membership for the approval's business. Do not accept `approver_id` from the browser.
3. Lock the canonical `approvals` row with `FOR UPDATE`; reject missing, cross-business, non-pending or invalid decisions.
4. Apply the existing approval-authority and separation-of-duties enforcement. Preserve the current final-status trigger as a database backstop.
5. Insert `approval_actions` and update `approvals.status/current_step` in the same transaction. Use `total_steps`, not a hard-coded level count.
6. Return the committed status/step. Start the action protocol only after the decision RPC succeeds; treat protocol enqueue/idempotency as its own follow-up contract.
7. Replace both direct browser mutation sequences in `src/pages/Approvals.tsx` with the RPC. Keep the UI's loading, error and success behavior truthful.
8. Add database regressions for approve, reject, intermediate approval, final approval, duplicate/concurrent decision, requester self-approval, non-approver, cross-business actor, forged actor ID (not accepted by RPC), rollback when audit/action write fails, and preservation of the enforcement trigger.
9. Add a negative control proving a failed decision does not leave either a changed approval row or an orphan action row.

### Closure evidence
- Migration replay on a fresh supported PostgreSQL version.
- SQL regression suite and existing approval/RLS suites pass on exact head.
- Frontend unit tests, typecheck, lint and build pass on exact head.
- Source readback confirms the page uses only the atomic RPC for decisions.
- Independent review confirms membership/authority/SoD checks and transaction semantics.
- No production migration, live approval mutation or production release is part of this branch.

## Existing reliability work to preserve
- `supabase/migrations/zzzzzzzzz_event_bus_duplicate_processing_guard.sql` serializes event processing by event ID with a transaction-scoped advisory lock and a processed-state recheck.
- `tests/database/14_event_bus_duplicate_processing.sql` checks settled-event idempotency, retry after handler failure and end-to-end deduplication.
- `tests/database/15_event_bus_concurrent_dispatch.sh` creates two independent PostgreSQL sessions and verifies one handler invocation under overlap.
- The in-memory `src/lib/businessEventBus.ts` currently has no discovered application consumer in the inspected tree. Treat it as a local observer/test utility unless a real caller is found; do not route durable business effects through it.

## Safety and integration constraints
- Preserve the existing master integration, Ads Gate, rebranding, SEO and payment PRs. This branch is isolated from them.
- No blind merge, migration-history rewrite, generated-manifest hand edit, production DB change, customer-data change, live payment, secret change, DNS change or production release.
- River Ways platform administration remains separate from customer business roles.
- Vercel remains Free/Hobby. Do not buy an upgrade to obtain a Preview.
- Status labels must remain distinct: implemented ≠ tested ≠ verified ≠ independently validated ≠ certified ≠ released.

## Current status
- Source mapping and P0 defect identification: **implemented in this workfile; source-readback complete**.
- Atomic approval RPC, frontend integration and regression suite: **not yet implemented**.
- Event reliability, authorization, intelligence, module contracts, AI governance and cross-module journey work: **mapped; implementation remains open**.
- Production: **NO-GO**.
