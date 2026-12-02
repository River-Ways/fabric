# DOMAIN: SUPPORT

**Purpose:** one support operation - cases, a configurable case taxonomy, SLA clocks,
a customer journey, cross-module context, deterministic AI assistance and insight -
without a second ticketing system.

**Canonical model:** `public.tickets` IS the case. The domain extends it additively
(contact / deal / invoice / task / project / conversation links, SLA clocks, journey
stage, escalation, close timestamps, reply clocks). There is no `support_cases` table.
`ticket_replies` remains the conversation record. Legacy readers
(`get_ticket_stats`, `get_ticket_with_replies`, `log_ticket_activity`) are repaired in
place so older pages keep working.

**Responsibilities**
- Configurable taxonomy: `support_case_statuses`, `support_case_priorities`,
  `support_sla_policies`, `support_journey_stages` (seeded per business, editable by
  owner/admin).
- Case lifecycle: create, update, transition (guarded), assign, escalate, close.
- SLA: policy selection, first-response and resolution clocks, breach + overdue state.
- Customer journey: ordered stages, step completion, approval-required stages,
  optional materialisation into real `tasks` rows.
- Context: link a CRM contact, deal, invoice, task, project or chat conversation; the
  server verifies the target belongs to the caller's business.
- Cross-module: a follow-up is a real `tasks` row, linked in `entity_relationships`;
  case events go through `emit_business_event` so automations can react; staff are
  notified through the canonical `notifications` table.
- Insight: open/active/waiting/resolved, first-response and resolution medians, SLA
  compliance and breaches, per-assignee load, priority mix, trend.
- AI assistance: proposal-only suggestions (summary, knowledge, reply, next action,
  repeat-issue, escalation) stored in `support_ai_suggestions`; a human applies or
  dismisses. Consequential actions require owner/admin/manager.

**State machine:** statuses are data, not an enum. Each status carries a `category`
(`open`, `active`, `waiting`, `resolved`, `closed`) and the database enforces
transition legality plus the rule that a case cannot be closed while unresolved.
Priority is also data (key, label, rank, colour token, first-response and resolution
minutes).

**RPC surface (all membership-guarded, SECURITY DEFINER)**
`support_case_create`, `support_case_update`, `support_case_transition`,
`support_case_assign`, `support_case_escalate`, `support_case_board`,
`support_case_detail`, `support_case_journey`, `support_case_advance_stage`,
`support_case_link`, `support_case_create_task`, `support_case_config`,
`support_upsert_status`, `support_delete_status`, `support_upsert_priority`,
`support_upsert_sla_policy`, `support_upsert_journey_stage`, `support_insights`,
`support_ai_suggest`, `support_apply_suggestion`, `support_dismiss_suggestion`.

Internal helpers (seeding, SLA application, activity, notifications, suggestion
storage) are not client-callable. The grant closure
`zzzz..._support_helper_grants_closure.sql` re-asserts that after
`998_create_all_missing_tables.sql` grants EXECUTE on every function.

**Security boundary**
- Tenant isolation: every function resolves the caller through `get_current_staff()`
  and scopes reads/writes to `business_id`; cross-tenant ids raise `42501`.
- RLS on every support table, plus the extended `tickets` and `ticket_replies`.
- Owner/admin gate for taxonomy and SLA configuration.
- Owner/admin/manager gate for approval-required journey stages and consequential
  AI actions.
- `anon` holds no support privilege.

**AI boundary (explicit):** suggestions are deterministic, grounded in the case and
its tenant-scoped records, and never mutate the case. There is no external model call
in this layer; an LLM can be added later behind the same proposal/apply contract
(see `ask-avenize`) without changing the approval model. Missing data produces no
suggestion rather than a fabricated one.

**Acceptance evidence**
- `tests/database/65_support_command_centre.sql`: creation, SUP numbering, SLA clocks,
  tenant isolation (42501), journey completion, task creation + graph link, project
  link, transition rules, insights, legacy helpers, and the grant boundary.
- `tests/database/66_support_tenant_isolation_matrix.sql`: positive controls for every
  public RPC as the owning tenant, then a negative call for all 21 public RPCs as a
  different tenant, plus the effective grant matrix after the whole chain
  (anon 0, authenticated 21 public RPCs, service_role 32, PUBLIC 0).
- `tests/frontend/lib/supportCommandCentre.test.ts`: SLA derivation, taxonomy
  categories, default status selection, AI proposal-only contract, server-side
  assignment.
- Full chain: 471/471 migrations apply cleanly on fresh `postgres:15` and
  `postgres:17`; both database suites pass on both majors; design, schema-drift,
  accessible-name, dead-UI and contract gates pass.

**Live application preflight (read-only):**
`SUPABASE_DB_URL=... python3 scripts/preflight_support_live.py` compares the
migration's expected dependencies against the actual database, not migration
history: no pre-existing support objects, the `tickets` columns and legacy
status/priority CHECKs, the source CHECK, the event-bus argument names, the graph
origin vocabulary, knowledge scoping through `kb_spaces.business_id`, the task
CHECK values, `staff.active`, and the number sequence. Every statement runs in
`BEGIN READ ONLY`; it prints `READY TO APPLY` or a blocking mismatch list.

**Non-goals:** no separate support application, no duplicate customer or case table,
no client-side permission decision, no auto-applied consequential action, no mock data.
