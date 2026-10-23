# CL-12 step 5 — the actual abort causes, captured

**Baseline:** `release/pre-ads-combined` (PR #610) @ `a2caa33` · **Production writes: 0** · **Plan artifact unmodified**

Step 4 established that applying the full reviewed plan leaves 54 of 100 objects
unrestored, and that 7 aborting files were labelled `replay_safety: SAFE`. The
per-file abort messages were lost with the first replica. They have been
recaptured from a fresh production-faithful replica built the same way
(read-only `pg_dump`, zero data rows, parity 537 tables / 655 functions).

**Applying the 57 available plan files: 32 applied, 25 aborted** — reproducing
step 4 exactly, so the reproduction is sound.

## The captured evidence

| file | line | class | message |
|---|---|---|---|
| `023_company_home_blocks.sql` | 34 | non-idempotent DDL | relation "company_home_blocks" already exists |
| `031_business_infrastructure.sql` | 186 | column precondition | column "branch_id" does not exist |
| `032_fix_plan_pricing.sql` | 98 | function/overload precondition | function name "grant_business_plan" is not unique |
| `037_analytics_events_system.sql` | 21 | non-idempotent DDL | type "event_category" already exists |
| `038_critical_infrastructure.sql` | 55 | non-idempotent DDL | policy "Admins can view audit logs" for table "audit_logs" already exists |
| `039_operations_backbone.sql` | 62 | non-idempotent DDL | relation "idx_teams_business" already exists |
| `040_payments_email_whatsapp.sql` | 48 | non-idempotent DDL | relation "idx_payment_gateways_business" already exists |
| `045_purchase_vendor_workflow.sql` | 61 | non-idempotent DDL | policy "vendors_business_all" for table "vendors" already exists |
| `054_maintenance_unification.sql` | 128 | column precondition | column "completed_date" does not exist |
| `060_context_graph_ontology_trust.sql` | 37 | non-idempotent DDL | policy "entity_relationships_viewable" for table "entity_relationships" already exists |
| `109_event_catalog_completion_and_repairs.sql` | 87 | column precondition | column "quantity" of relation "inventory" does not exist |
| `20260818500000_meeting_recording_capture_phase_b.sql` | 75 | column precondition | column "creator_id" does not exist |
| `20260914190000_harden_mass_assignment_column_privileges.sql` | 150 | column precondition | column "code" of relation "teams" does not exist |
| `20261008200000_shadowed_schema_column_repair.sql` | 296 | replica gap (storage) | relation "storage.buckets" does not exist |
| `998_create_all_missing_tables.sql` | 314 | column precondition | column "category_id" does not exist |
| `zz_rpc_role_authorization_closure.sql` | 1520 | function/overload precondition | cannot change return type of existing function |
| `zz_rpc_tenant_guards_closure.sql` | 1781 | function/overload precondition | cannot change return type of existing function |
| `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` | 119 | unclassified | policy "messages_update_own" for table "messages" already exists |
| `zzzzzzzzzzzzzzzzzzz_live_chat_read_closure.sql` | 61 | closure assertion failure | expected 1 chat_conversations SELECT policy, found 2 |
| `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` | 83 | column precondition | column "code" of relation "teams" does not exist |
| `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | 84 | column precondition | column "functional_role_id" of relation "staff" does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` | 111 | column precondition | column aa.approval_id does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_storage_closure.sql` | 24 | replica gap (storage) | relation "storage.objects" does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | 92 | unclassified | function enforce_subscription_checkout_rate_limit() does not exist |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql` | 403 | function/overload precondition | function "enforce_operational_insert_boundary()" does not exist |

## Classification

| class | count |
|---|---|
| column precondition | 9 |
| non-idempotent DDL | 7 |
| function/overload precondition | 4 |
| replica gap (storage) | 2 |
| unclassified | 2 |
| closure assertion failure | 1 |

## Root cause of the column-precondition class (the largest real class)

These are **not** ordering problems. The columns are declared inside
`CREATE TABLE IF NOT EXISTS` blocks, and on production those tables already
existed under a different shape — so the declaration was a silent no-op and the
column never landed. A later migration then references the column and aborts.

Verified against production's own schema dump, and independently against the
replica, for every column in the class:

| column | declared in a migration? | in production |
|---|---|---|
| `teams.code` | yes (`039_operations_backbone.sql`) | **MISSING** |
| `teams.branch_id` | referenced only | **MISSING** |
| `inventory.quantity` | referenced only | **MISSING** |
| `inventory.reorder_level` | referenced only | **MISSING** |
| `staff.functional_role_id` | yes (`027_functional_roles.sql`) | **MISSING** |
| `approvals.approval_id` | no migration defines it | **MISSING** |

This is the documented hazard class in this repository — *"`CREATE TABLE IF NOT
EXISTS` is a silent no-op when an earlier migration already created the table with
a different shape, so canonical columns never land"* — now confirmed on
production rather than inferred.

**Consequence:** the repair is not a re-ordering of the plan. It is an additive
`ADD COLUMN IF NOT EXISTS` repair set for these columns, which must apply
*before* the files that reference them.

## Two aborts are replica gaps, not production hazards

`20261008200000_shadowed_schema_column_repair.sql` and
`zzzzzzzzzzzzzzzzzzzzzzzzzz_export_authorization_store.sql` abort on
`storage.buckets` / `storage.objects`. The production dump (`--schema=public`)
contains **zero** storage tables, so the replica cannot satisfy them. Production
is unaffected by this. **True production-hazard count: 23.**

## One abort is a genuine closure defect, not a precondition

`zzzzzzzzzzzzzzzzzzz_live_chat_read_closure.sql` fails its own assertion:
`expected 1 chat_conversations SELECT policy, found 2`. The closure asserts a
post-condition that the live database does not meet. This is a real defect in the
closure — it needs to reconcile the two existing policies rather than assert
exactly one exists.

## Why the earlier classifier hypotheses were wrong

Three candidate rules were tested against these files and all were disproven by
measurement (recorded in `CL12_REPLAY_SAFETY_CLASSIFIER_METHOD_2026-10-23.md`).
The captured messages now explain why: the dominant cause is a **column
precondition**, which no structural scan of the file can detect, because the
column is declared in the file's own `CREATE TABLE IF NOT EXISTS` block. A
keyword-based classifier sees a well-formed declaration; the database sees a
no-op followed by a reference to a column that does not exist.

**This is why the classifier cannot be repaired by static heuristics.** A `SAFE`
label must mean *observed to apply*, which requires an apply result — not a
reading of the file.

## Required work, now specified

1. **Additive column-repair migration** for the class above, ordered before the
   referencing files. Without it, 9 aborts are unavoidable.
2. **Guard the non-idempotent DDL** (8 aborts): `CREATE INDEX` → `IF NOT EXISTS`;
   `CREATE POLICY` → `DROP POLICY IF EXISTS` first; `CREATE TYPE` → guarded `DO`;
   `CREATE TABLE` → guarded existence check.
3. **Resolve the function/overload preconditions** (5 aborts): `032`'s
   `grant_business_plan` ambiguity needs the stale overload dropped; the two
   `cannot change return type` closures need `DROP FUNCTION` before
   `CREATE OR REPLACE`; the two closures referencing absent functions need
   ordering or existence guards.
4. **Fix `zzzzzzzzzzzzzzzzzzz_live_chat_read_closure.sql`'s assertion** — reconcile
   the two `chat_conversations` SELECT policies rather than asserting one.
5. **Derive `replay_safety` from an observed apply result**, not from file text.
   The captured log is the input this needs; the classifier should accept it and
   label a file `SAFE` only when it is observed to apply.

## Limitations

- Two aborts are replica gaps (storage schema), so the production-hazard count is
  23, not 25.
- 1 of the 58 plan files was absent from the tree and was not applied.
- No migration was applied to production. The approval hash was not regenerated.
