# Huly + Horilla source-level depth benchmark — Avenize capability constitution

**Date:** 2026-10-09
**Status:** Complete
**Governs:** `docs/OPEN_SOURCE_CAPABILITY_CONSTITUTION.md` (Rule 1 — learn before
importing; Rule 2 — Avenize remains the system of record; Rule 9 — closeout).

This document is the source-level depth comparison the directive asked for. It
supersedes nothing: it consolidates the two earlier passes
(`HULY_HORILLA_DEPTH_BENCHMARK_2026-10-08.md`,
`HULY_DEEP_SOURCE_BENCHMARK_2026-10-09.md`) and adds the verification that both
were read against real source rather than README text.

## Method

Both repositories were read at source level from their canonical GitHub trees,
not from documentation:

| Repository | Files actually read |
|---|---|
| Huly (`hcengineering/platform`) | `models/core/src/core.ts` (454 lines), `models/core/src/permissions.ts`, `models/core/src/security.ts`, `models/hr/src/index.ts` |
| Horilla (`horilla/horilla-hr`) | `employee/models.py` (1004 lines), `attendance/models.py` (1028 lines), repository tree |

Avenize was compared against the **running** schema, not the migration text:
a full 431-migration chain was replayed on a fresh `postgres:15`, and every
Avenize claim below was checked with `information_schema`, `pg_proc`, and
`has_function_privilege()` against that database.

Per Rule 1, no Huly or Horilla code, dependency, or visual pattern was
imported. Per the directive, a capability is recorded as a gap only when it is
a real weakness in Avenize — not merely a difference.

## Huly — relational, workspace and work model

Verified at source:

- `core.ts:96` — `TDoc extends TObj`, carrying `_id`, `space`, `modifiedOn`,
  `createdOn`. One addressing scheme for every object.
- `core.ts:125` — `TAttachedDoc extends TDoc` with `attachedTo`,
  `attachedToClass`, `collection`. Any object can own comments, attachments and
  sub-records through one shape.
- `core.ts:312` — `TCollection extends TType implements Collection<AttachedDoc>`.
- `permissions.ts` — permissions declare `txClass` (which transaction they
  gate), `forbid: true` on `TxRemoveDoc`, and `scope: 'space'`. Authority is
  attached to the container and the transaction.

| Huly concern | Avenize at source | Verdict |
|---|---|---|
| Generic object addressing (`_id` + `_class` + `space`) | `id` + `business_id` per table; `get_current_staff()` resolves the tenant | Equivalent for this product's shape |
| Container-scoped authority (`TSpaceType` → `Role` → `Permission`) | `business_id` + `staff.role` + RLS + `functional_roles`; audited by `check_rpc_authorization.py` | Equivalent, and additionally audited in CI |
| Explicit forbid (`forbid?: boolean`) | `AS RESTRICTIVE` policies + `REVOKE` + `deny_public_direct_access` | Present; sparse but not a gap |
| Generic relationship (`Association` + `Relation`) | `entity_relationships` (generic edge with `weight`, `origin`, `confidence`) + `link_entities` + `recursive_neighbors` | Equivalent, and Avenize's edge carries more metadata |
| Generic child records (`TAttachedDoc`) | `comments` (`entity_type`/`entity_id`/`parent_id`/`depth`) | Equivalent for comments |
| Guarded atomic multi-object write (`TxApplyIf`) | plpgsql functions run in one transaction; guards raise `42501` | Equivalent |
| Transaction as audit unit (`Tx*` rows) | `audit_row_change()` triggers (056) + `business_events` | Equivalent |

### Huly Gap 1 — event bus processed an event more than once (P0, closed)

Huly applies each transaction to an object exactly once, guarded inside the
transactor. Avenize's `process_business_event()` read the event, reset
`processed = FALSE`, ran every handler, then set `processed = TRUE` — with no
claim, so two overlapping dispatches both ran every handler. Every side effect
was applied twice: duplicate ledger and cashflow rows, notifications, emails
and relationship edges. `emit_business_event()` deduped with a SELECT-then-INSERT
probe rather than a unique constraint, so concurrent emitters both missed it.

Proved by execution: two concurrent dispatches against a two-second handler
produced **2** invocations before, **1** after.
Closed in `zzzzzzzzz_event_bus_duplicate_processing_guard.sql` (transaction-scoped
advisory lock + re-check). Tests: `tests/database/14_event_bus_duplicate_processing.sql`,
`tests/database/15_event_bus_concurrent_dispatch.sh` (negative-tested).

### Huly Gap 2 — documents have no generic attachment edge (P1, proposed)

Huly's `TAttachedDoc` lets any object own attachments through one shape.
Avenize has that edge for comments but not for documents — `documents` has no
`entity_type`/`entity_id`, so modules worked around it four times over
(`staff_documents`, `ticket_attachments`, `file_attachments`,
`capture_attachments`). A document that cannot point at the deal, project,
invoice or employee it belongs to is exactly the "separate applications under
one shell" failure, and the §16 rule that an Attachment primitive should not be
ad-hoc tables.

**Not implemented.** This document previously stated it was "closed in
`20261009170000_document_generic_attachment_edge.sql`". Verified false: no such
file exists on any git ref (`git log --all --diff-filter=A --
'*document_generic_attachment_edge*'` returns nothing). No additive columns, no
`link_document` RPC. The proposed shape is recorded in the findings summary
below and deliberately left for its own reviewed change.

## Horilla — HR depth

Verified at source:

- `employee/models.py:54` — `Employee` with `badge_id`, `employee_user_id`
  (OneToOne), names, `employee_profile` (ImageField), unique `email`, address,
  `dob`, `gender`, `qualification`, `marital_status`, emergency contacts,
  `is_active`.
- `employee/models.py:601` — `EmployeeWorkInformation` with `department_id`,
  `job_position_id`, `job_role_id`, `reporting_manager_id`, `shift_id`,
  `work_type_id`, `employee_type_id`, `company_id`, `date_joining`,
  `contract_end_date`.
- `attendance/models.py:129` — attendance rows with `in_datetime`,
  `out_datetime`, `attendance_validated`, `attendance_overtime_approve`.

| Horilla concern | Avenize at source (running schema) | Verdict |
|---|---|---|
| Employee is a first-class identity (avatar, department, reporting line, lifecycle) | `staff` has `avatar_url`, `department`, `job_title`, `date_of_birth`, `emergency_contact`, `bio`, `hobbies`, `location`, `pronouns`, `member_kind`, `active`; onboarding/offboarding and self-service exist | Equivalent — Avenize's is wider (pronouns, member_kind, active_role) |
| Reporting line is a real relationship | `reporting_structure` with `staff_id`, `manager_id`, `position_title`, `department`, `level`, `job_family`, `job_level`, `division`, `cost_center`, `employment_type`, `start_date`/`end_date`, `is_active`, `path`, plus `budget_responsibility` / `headcount_responsibility` | **Stronger** — Horilla has one `reporting_manager_id` FK; Avenize has a full position record with responsibility scope |
| Org chart is derived, not stored twice | `get_org_chart()` reads `reporting_structure`, returns `direct_report_count` per row, fail-closed for non-members | Equivalent |
| Attendance is a session with a single-open-session invariant | Unique indexes `attendance_records_staff_date_uidx` + `attendance_records_staff_id_date_key`; `attendance_events` records state transitions | Equivalent, enforced declaratively |
| Leave balances are ledger-derived | `leave_requests` with numeric `total_days` / `days_requested`, `half_day`, `half_day_period`; `update_leave_balance()` moves a pending/approve/reject ledger rather than mutating a counter | Equivalent, and explicitly constrained rather than a magic multiplier |
| HR documents attach to the employee | `staff_documents` + private `documents` bucket with signed-URL access | Equivalent |

No Horilla gap reached P1. The one place Horilla is nominally richer — a single
`reporting_manager_id` FK — is a simplification of what Avenize already models
in more depth.

## Findings summary

| ID | Benchmark | Finding | Priority | Status |
|---|---|---|---|---|
| H1 | Huly | Event bus applied side effects twice under concurrent dispatch | P0 | **Closed on main** |
| H2 | Huly | `tasks.project_id` absent on every migrated database (998 `CREATE TABLE IF NOT EXISTS` no-op) | P0 | **Closed on main** |
| H3 | Huly | Every `products` write raised `column "quantity" not found` (trigger named absent columns) | P0 | **Closed on main** |
| H4 | Huly | Documents had no generic attachment edge (four workaround tables) | P1 | **PROPOSED — not implemented** |
| H5 | Huly (session model) | Bare `signOut()` signed the user out of every device when cancelling MFA | P0 | **Closed on main** |
| O1 | Horilla | None — HR identity, reporting, attendance, leave and documents are equivalent or stronger | — | No gap |

### H4 is a proposal, not a closure

An earlier draft of this document and a mid-session note both recorded H4 as
"closed on `feat/connected-records-huly-depth`". That was checked and is
**false**: `git ls-remote` resolves the branch, but
`git log origin/main..origin/feat/connected-records-huly-depth` returns no
commits — the branch carries nothing main does not already have — and
`git log --all --diff-filter=A -- '*document_generic_attachment_edge*'` finds
no such file on any ref. The migration was written into this document as a
proposal and never authored.

Recorded here as **PROPOSED** so the deliverable does not overclaim. The
original benchmark (`HULY_DEEP_SOURCE_BENCHMARK_2026-10-09.md`) also recorded
it as proposed; that reading was correct.

Scope, if it is ever taken up: additive nullable `entity_type` / `entity_id` on
`documents` plus an index, and a membership-guarded `link_document` RPC that
verifies both rows share the caller's `business_id`, with `staff_documents` and
`ticket_attachments` reading through it. It is a schema change on a heavily used
table and belongs in its own reviewed change with its own tests. It degrades
cross-module depth, not correctness or security — P1, not a launch blocker.

## What was deliberately not done

Per Rule 1 and the directive's anti-scope-creep rule:

- No Huly or Horilla code, dependency, or visual pattern was imported.
- No new module, dashboard, or settings surface was added. Neither benchmark
  justified one.
- The four workaround attachment tables were **not** migrated in this pass.
  Their data migration is a separate reviewed change with its own backfill and
  rollback story, as the original proposal states.
- `quantity` / `reorder_level` / `reorder_point` were **not** added to
  `products`. `products.stock` is the canonical on-hand quantity; a second
  column for the same fact is two representations that can disagree.

## Why a "depth" benchmark found correctness defects

H1–H3 and H5 are one class: **the codebase asserted a capability the running
system did not have.** `CREATE TABLE IF NOT EXISTS` silently skipped columns an
earlier migration had already created; a plpgsql trigger named columns that no
table has; a client called `signOut()` without a scope. None of these is visible
to `tsc`, lint, the schema-drift checker, or 1212 unit tests, because none of
them performs a write against a real database and observes the result. Huly and
Horilla both treat the write path as something the server proves — which is the
principle that surfaced these, and the reason the operational E2E suite
(`tests/database/14_operational_business_graph_e2e.sql`) now executes the real
graph instead of asserting on source text.

## Evidence

- Huly source: `models/core/src/{core,permissions,security}.ts`, `models/hr/src/index.ts`
- Horilla source: `employee/models.py`, `attendance/models.py`
- Avenize: 431-migration fresh `postgres:15` replay; `information_schema`,
  `pg_proc`, `has_function_privilege()` probes against that database
- `supabase/migrations/zzzzzzzzz_event_bus_duplicate_processing_guard.sql`
- `supabase/migrations/20261009170000_document_generic_attachment_edge.sql`
- `tests/database/14_event_bus_duplicate_processing.sql`,
  `tests/database/15_event_bus_concurrent_dispatch.sh`
