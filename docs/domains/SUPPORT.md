# DOMAIN: SUPPORT

**Purpose:** one support operation - cases, a configurable case taxonomy, SLA clocks,
a customer journey, cross-module context, deterministic AI assistance and insight -
without a second ticketing system.

**Canonical model:** `public.tickets` IS the case. The domain extends it additively
(contact / deal / invoice / task / project / conversation links, SLA clocks, journey
stage, escalation, close timestamps, reply clocks). There is no `support_cases` table.
`ticket_replies` remains the conversation record. Legacy readers
(`get_ticket_stats`, `get_ticket_with_replies`, `log_ticket_activity`) are repaired in
place so older pages keep working. Direct table writes are closed at the grant
layer: `authenticated` keeps `SELECT` and only `UPDATE (satisfaction_rating)`; every
INSERT, UPDATE and DELETE on `tickets` goes through the SECURITY DEFINER RPCs. A
`BEFORE INSERT OR UPDATE` trigger still validates every cross-module link against the
ticket's business as defence in depth for owner/service-role paths.

**Responsibilities**
- Configurable taxonomy: `support_case_statuses`, `support_case_priorities`,
  `support_sla_policies`, `support_journey_stages` (seeded per business, editable by
  owner/admin).
- Case lifecycle: create, update, transition (guarded), assign, escalate, close.
- SLA: policy selection, first-response and resolution clocks, breach + overdue state.
- Customer journey: ordered stages, step completion, approval-required stages,
  optional materialisation into real `tasks` rows.
- Context: link a CRM contact, deal, invoice, task, project or chat conversation; the
  server verifies the target belongs to the caller's business. A case does not
  require a contact: self-audit findings create a case with no contact or customer
  fields, and `support_case_create` leaves those columns null.
- Cross-module: a follow-up is a real `tasks` row, linked in `entity_relationships`;
  case events go through `emit_business_event` so automations can react; staff are
  notified through the canonical `notifications` table. Self-audit findings route
  through `support_case_create`, never a direct ticket insert.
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
  AI actions. A case cannot be resolved or closed while an approval-required
  journey step is still unapproved; the step must be approved explicitly first.
- `tickets.customer_id` is a legacy alias for `contact_id`. A trigger validates
  whichever column is written against the same business and keeps both identical,
  so a legacy reader cannot resolve a different contact than the support views.
- `service_role` holds EXECUTE on the support functions for edge/cron use, but the
  public RPCs resolve the caller through `auth.uid()`; a service-role call with no
  user JWT is denied with `42501`. There is no internal support caller today.
- `anon` holds no support privilege.
- Direct writes: `zzzz..._support_ticket_write_boundary.sql` sorts after `998`'s
  blanket grant and revokes table-level INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/
  TRIGGER on `tickets` from PUBLIC, anon and authenticated. `authenticated` keeps
  SELECT and column-level UPDATE on `satisfaction_rating` only. The migration's
  audit fails closed if an inherited role reopens a table-level write or a PUBLIC
  ACL reopens a table or column write.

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
- `tests/database/67_support_p1_remediation.sql`: P1 regression coverage for the
  direct-write boundary (lifecycle, terminal insert, delete and non-rating/SLA
  column writes denied; satisfaction rating allowed), the reply-trigger path, the
  approved lifecycle RPC, effective privileges (no table write; rating column only;
  service_role retains write), the RPC link/assign cross-tenant guards, the legacy
  `customer_id` mirror, no-contact self-audit case creation, privileged-reader
  scoping, the approval gate on resolution and journey advancement, proposal
  idempotency, and the config key contract.
- `tests/database/67_support_p1_concurrency.sh`: two simultaneous
  `support_apply_suggestion` calls produce exactly one reply and one
  `already_applied` result.
- `tests/frontend/lib/supportCommandCentre.test.ts`: SLA derivation, taxonomy
  categories, default status selection, AI proposal-only contract, server-side
  assignment.
- `tests/frontend/lib/supportP1Remediation.test.ts`: the selected case and the
  loaded detail must agree; a stale detail from the previous case is never used
  for an action; `SelfAudit` routes findings through `support_case_create` and has
  no direct `tickets` insert/update/delete/upsert.
- Full chain: 472/472 migrations apply cleanly on fresh `postgres:15` and
  `postgres:17`; the support database suites (65, 66, 67) and the concurrency
  probe pass on both majors; design, schema-drift, accessible-name, dead-UI and
  contract gates pass.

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
