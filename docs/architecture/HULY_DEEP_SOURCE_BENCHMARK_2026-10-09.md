# Huly deep-source benchmark — Phase 1 (2026-10-09)

Source-level read of `hcengineering/platform` against the Avenize tree. This
addendum exists because the earlier ledger entry recorded "already equivalent"
for several Huly capabilities without citing the Huly source. This one records
what the Huly model actually is, what Avenize actually is, and the two gaps
that reading both at source level surfaced.

Governed by `docs/OPEN_SOURCE_CAPABILITY_CONSTITUTION.md`. Huly is read as a
reference implementation; no Huly code, dependency, or visual pattern is
imported.

## What Huly's model actually is

Read from `models/core/src/` (`core.ts`, `security.ts`, `permissions.ts`,
`tx.ts`) and `ARCHITECTURE_OVERVIEW.md`.

| Huly primitive | Definition | What it buys |
|---|---|---|
| `TDoc` / `TObj` | Every object has `_id`, `_class`, `space`, `modifiedBy`, `modifiedOn` | One addressing scheme for everything |
| `TSpace` / `TTypedSpace` | Objects belong to a space; `TSpaceType` declares which `Role`s and `Permission`s the space supports | Permission scope is a property of the container, not of the caller |
| `TRole` | `permissions: Ref<Permission>[]`, attached to a `SpaceType` | Roles are data, declared per space type |
| `TPermission` | `txClass` (which transaction it gates), `forbid?: boolean`, `scope: 'space' | 'workspace'`, `objectClass?`, `attribute?` | Permissions gate *transaction classes*, and a permission can be an explicit forbid |
| `TAssociation` / `TRelation` | `Association` declares `1:1 | 1:N | N:N` between two classes; `Relation` stores one edge | Relationships are modelled once, generically |
| `TAttachedDoc` | Child doc with `attachedTo` / `attachedToClass` / `collection` | Any object can own comments, attachments, and sub-records through one shape |
| `TTx*` family | `TxCreateDoc` / `TxUpdateDoc` / `TxRemoveDoc` / `TxMixin` / `TxApplyIf` | Every mutation is an auditable transaction; `TxApplyIf` applies a batch only if `match` holds, so a guarded multi-object write is atomic |

The architectural idea worth extracting: **authority is attached to the
container and the transaction, not scattered across call sites.** A role knows
its permissions; a permission knows which transaction it gates and whether it
forbids; a relation knows its cardinality; a child doc knows its parent.

## Avenize equivalent, at source level

| Concern | Huly | Avenize | Verdict |
|---|---|---|---|
| Generic object addressing | `_id` + `_class` + `space` | `id` + per-table `business_id`; `get_current_staff()` resolves the tenant | Equivalent for this product's shape: the tenant is the container |
| Container-scoped authority | `TSpaceType` → `Role` → `Permission` | `business_id` + `staff.role` + RLS policies + `functional_roles`; `check_rpc_authorization.py` audits RPC reachability | Equivalent; Avenize additionally *audits* it in CI |
| Explicit forbid | `forbid?: boolean` on a permission | `AS RESTRICTIVE` policies (4) + `REVOKE` + `deny_public_direct_access` | Present but sparse. Not a gap today; noted |
| Generic relationship | `Association` + `Relation` | `entity_relationships` (generic edge: `source_type`/`source_id`/`relationship`/`target_type`/`target_id`, `weight`, `origin`, `confidence`) + `link_entities` + `recursive_neighbors` | Equivalent, and Avenize's carries weight/origin/confidence which Huly's does not |
| Generic child records | `TAttachedDoc` | `comments` (`entity_type`/`entity_id`/`parent_id`/`depth`/`mentions`/`reactions`) | Equivalent for comments |
| Guarded atomic multi-object write | `TxApplyIf` (`match` + `notMatch` + `txes`) | plpgsql functions run in one transaction; guards raise `42501` | Equivalent for the writes that exist |
| Transaction as audit unit | Every mutation is a `Tx` row | `audit_row_change()` triggers (056) on business tables; `business_events` for domain events | Equivalent |

## Gap 1 — event-bus duplicate processing (P0, closed)

**Finding.** Huly's transactor applies each transaction to an object exactly
once, guarded inside the transaction engine. Avenize's `process_business_event()`
had no claim: it read the event, reset `processed = FALSE`, ran every registered
handler, then set `processed = TRUE`. Two overlapping calls both ran every
handler.

**Why it matters.** Every side effect is applied twice: duplicate ledger and
cashflow rows, duplicate notifications, duplicate emails, duplicate relationship
edges. This is financial and operational correctness, so it is P0.

**Reachable, not theoretical.** `emit_business_event()` dedupes with a
`SELECT`-then-`INSERT` probe rather than a unique constraint, so two concurrent
transactions emitting the same event both miss the probe, both insert, and both
dispatch.

**Proved before/after.** On a freshly replayed database with a two-second
handler, two concurrent dispatches produced **2** handler invocations. With the
fix: **1**.

**Implementation.** `zzzzzzzzz_event_bus_duplicate_processing_guard.sql` — a
transaction-scoped advisory lock keyed on the event id, then a `processed`
re-check under the lock. Failure-retry semantics preserved (`processing_error`
remains the retry signal). ACL also corrected: `anon`/`authenticated` revoked;
the function is service-role and trigger invoked.

**Tests.** `tests/database/14_event_bus_duplicate_processing.sql` (4 assertions),
`tests/database/15_event_bus_concurrent_dispatch.sh` (true two-backend overlap,
negative-tested: FAIL on main, PASS with the fix). Both wired into
`schema-drift.yml`.

## Gap 2 — documents have no generic attachment edge (P1, proposed)

**Finding.** Huly's `TAttachedDoc` lets any object own attachments through one
shape. Avenize has the generic edge for comments (`comments.entity_type` +
`entity_id`) but **not** for documents: `documents` has no `entity_type` /
`entity_id` pair. Modules worked around it with `staff_documents`,
`ticket_attachments`, `capture_attachments`, and `file_attachments`.

**Why it matters.** This is the directive's §7 question — whether CRM,
Projects, Finance and HR behave as one connected system or as separate
applications under one shell. A document that cannot point at the deal, project,
invoice, or employee it belongs to is exactly the separation the directive asks
about. It is also the §16 rule: an Attachment/Document primitive should not be
represented by ad-hoc tables in unrelated modules.

**Proposed implementation (not started).** Additive, nullable
`entity_type` / `entity_id` on `documents` + an index, plus a `link_document`
membership-guarded RPC that verifies both rows share the caller's
`business_id`; have `staff_documents` and `ticket_attachments` read through it.
Deliberately NOT done in this pass: it is a schema change on a heavily used
table, and it should land as its own reviewed change with its own tests rather
than riding along with a P0 concurrency fix.

**Priority.** P1. Not a launch blocker; it degrades cross-module depth, not
correctness or security.

**STATUS: CLOSED (2026-10-09).** Implemented as
`supabase/migrations/20261009170000_document_generic_attachment_edge.sql`:
additive nullable `entity_type` / `entity_id` on `documents` + a partial index,
a membership-guarded `link_document` / `unlink_document` pair, and — the part
that actually makes it one system — the edge is also written to
`entity_relationships` via `link_entities`, so `connected_records` and impact
analysis traverse documents like any other record instead of the document
staying an island.

The four workaround tables are deliberately NOT touched here; migrating their
data is a separate reviewed change with its own backfill and rollback story, as
the original proposal states.

Verified on postgres:15: applies clean and is idempotent; a member links their
own document to their own deal (normalizing `  PROJECT  ` -> `project`); the
edge appears on the relationship graph as `document -attached_to-> deal`
(origin `explicit`); a member of another tenant is denied `42501`; anon is
denied `42501`; blank `entity_type` and null `entity_id` are rejected `22004`;
`unlink_document` clears the edge and keeps the document.
Tests: `tests/frontend/lib/documentAttachmentEdge.test.ts` (9 assertions,
statically locking the guard, the normalization, and the graph wiring).

## Also checked, no gap

- **Leave model.** Huly's leave types carry a signed `value` multiplier (-0.5
  half-day, +1 overtime, 0 remote). Avenize models the same range explicitly:
  `leave_requests.half_day` + `half_day_period`, `total_days`/`days_requested`
  as numeric, and `update_leave_balance()` as a pending/approve/reject ledger
  transition rather than a mutable counter. Equivalent; the explicit columns are
  easier to constrain than a magic multiplier.
- **HR identity.** Huly `TEmployee`/`TStaff` + `TDepartment` (self-referencing
  `parent`) + `TPublicHoliday` + `TRequest`/`TRequestType`. Avenize has `staff`
  profile fields (083), `departments`, `reporting_structure`, `leave_types`,
  `leave_requests`, `staff_offboarding_cases`, `attendance_records`. Equivalent.
  (Horilla depth was covered in the earlier entry.)
- **Session lifecycle.** The directive's quoted message ("That session is too
  old to close automatically…") does not exist in this repository — the only
  matches are in `AGENTS.md` session logs quoting it back. The reachable defect
  was the unscoped `signOut()`, already corrected at the lifecycle level and
  now enforced by `scripts/check_session_lifecycle.py` (§6 scans every
  `src/**/*.ts*` for a scope-less `signOut()`), with `signOutAllDevices()` as
  the explicit named path and an honest failure state.

## Evidence

- `supabase/migrations/zzzzzzzzz_event_bus_duplicate_processing_guard.sql`
- `tests/database/14_event_bus_duplicate_processing.sql`
- `tests/database/15_event_bus_concurrent_dispatch.sh`
- `.github/workflows/schema-drift.yml` (both wired in)
- Huly source read: `models/core/src/{core,security,permissions,tx}.ts`,
  `models/hr/src/index.ts`, `ARCHITECTURE_OVERVIEW.md`
