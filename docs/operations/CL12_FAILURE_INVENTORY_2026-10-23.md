# CL-12 convergence plan: complete failure inventory

Date: 2026-10-23
Candidate: `97788dc` (`integrate/cl12-into-610`)
Evidence: `.artifacts/cl12/` (production probe output, per-migration error logs)
Production freeze: held. Every production statement below is `SELECT` /
`information_schema` / `pg_dump --schema-only`. Zero writes.

## Method

1. Built a replica from production itself: `pg_dump --schema-only --no-owner
   --no-privileges --schema=public --schema=auth --schema=storage`, restored into
   `postgres:15`, then applied the reviewed set with the real script's semantics.
2. Applied each failing migration with `ON_ERROR_STOP=0` inside one transaction to
   capture **all** errors, then took the **first** error per file — under
   `--single-transaction` the first error is the abort cause and the rest are
   "current transaction is aborted" cascade noise (990 of 1,004 messages).
3. For each cause, queried **production** directly to decide real vs artifact. The
   replica is a discovery tool, not the verdict.

## Result: 16 real aborts, 2 replica artifacts

18 files fail on the replica. Two of them fail **only** on the replica:

| File | Replica error | Production | Verdict |
|---|---|---|---|
| `999_security_fixes.sql` | relation `invites` does not exist | `invites` EXISTS | **ARTIFACT** — shim lacks it |
| `20261008200000_shadowed_schema_column_repair.sql` | `record "new" has no field "lifecycle_configuration"` | `storage.buckets.lifecycle_configuration`, its function AND its trigger all EXIST | **ARTIFACT** — see below |

Both are the same mechanism: `tests/database/ci_shim.sql` pre-creates a simplified
`storage.buckets` and omits `invites`. The production dump uses plain
`CREATE TABLE`, which cannot replace an existing table, so restoring it does not
repair the shim's shape. **The replica is not a faithful clone of `storage` or of
every table the shim touches.** Any future rehearsal must reconcile those two
schemas before applying.

## The 16 real aborts

All 16 are the same root class, and it is worse than a missing column:

> **The affected table already exists on production with an older shape.
> `CREATE TABLE IF NOT EXISTS` is a silent no-op, so the modern column is never
> created — and for 15 of 16, NO MIGRATION ANYWHERE IN THE CHAIN adds it either.**

Verified: for 15 of the 16 columns there is **no `ALTER TABLE ... ADD COLUMN`** in
any of the 500+ migration files. The chain defines the column only inside a
`CREATE TABLE` block that never executes on production. So this is not a plan
coverage gap that widening the set would fix — the object is undefined in the
repository's own schema definition.

| # | File | Object | Prod | Row count | Repair |
|---|---|---|---|---|---|
| 1 | `023_company_home_blocks.sql` | `performance_reviews.business_id` | 0 | 0 | ADD COLUMN; backfill from `staff.business_id` |
| 2 | `031_business_infrastructure.sql` | `assets.branch_id` | 0 | 0 | ADD COLUMN |
| 3 | `032_fix_plan_pricing.sql` | `staff_benefits.staff_id` | 0 | 0 | ADD COLUMN |
| 4 | `037_analytics_events_system.sql` | `user_activity_daily.activity_date` | 0 | 0 | ADD COLUMN |
| 5 | `038_critical_infrastructure.sql` | `documents.metadata` | 0 | 0 | ADD COLUMN |
| 6 | `039_operations_backbone.sql` | `staff_assignments.department_id` | 0 | 0 | ADD COLUMN |
| 7 | `040_payments_email_whatsapp.sql` | `emails.template_id` | 0 | 0 | ADD COLUMN |
| 8 | `054_maintenance_unification.sql` | `maintenance_requests.completed_date` | 0 | 0 | ADD COLUMN (view expects it) |
| 9 | `060_context_graph_ontology_trust.sql` | `claims.actual_outcome` | 0 | 0 | ADD COLUMN |
| 10 | `109_event_catalog_completion_and_repairs.sql` | `inventory.quantity` **and** `inventory.reorder_level` | 0 / 0 | 0 | ADD COLUMN — the dynamic trigger names both |
| 11 | `20260818500000_meeting_recording_capture_phase_b.sql` | `meeting_captures.creator_id` | 0 | **1** | ADD COLUMN; backfill from `staff_id` |
| 12 | `20260914190000_harden_mass_assignment_column_privileges.sql` | `teams.code` | 0 | 0 | ADD COLUMN |
| 13 | `998_create_all_missing_tables.sql` | `inventory.category_id` | 0 | 0 | ADD COLUMN |
| 14 | `zzz..._org_unit_lifecycle_closure.sql` | `teams.code` | 0 | 0 | ADD COLUMN |
| 15 | `zzz..._staff_directory_field_privacy.sql` | `staff.functional_role_id` | 0 | **38** | ADD COLUMN **nullable**, or backfill first |
| 16 | `zzz..._rls_policy_closure.sql` | `approval_actions` — missing **9 of 11** columns | see below | 0 | ADD 9 COLUMNS — see below |

### Two entries need care, not a blind `ADD COLUMN`

**#15 `staff.functional_role_id` — 38 rows.** The chain defines it
`NOT NULL REFERENCES functional_roles(id) ON DELETE CASCADE`. Adding it `NOT NULL`
to a 38-row table fails without a default. **And the migration that adds it
(`027_functional_roles.sql`) is in neither the plan nor the approval.** This file
is a *privacy* migration that REVOKEs table-wide `SELECT` on `staff` and re-grants
a column list including `functional_role_id`. It cannot apply until that column
exists. The repair must add the column additively and decide whether the REVOKE
should proceed at all while `027` is out of scope — this is a **scope decision for
the owner**, not a mechanical fix.

**#16 `approval_actions` is missing 9 of its 11 chain columns — not a missing
`approvals` column, and not a column-name error.** I initially mis-attributed this
and the correction matters:

- Production's `approvals` uses `id` (12 columns, complete). It is NOT the problem.
- Production's `approval_actions` has only `id, business_id, created_at`. The chain
  (`039_operations_backbone.sql:250`) defines 11 columns including
  `approval_id UUID NOT NULL REFERENCES approvals(id)`, `step INTEGER NOT NULL`,
  `approver_id UUID REFERENCES staff(id)`, `action TEXT NOT NULL CHECK (...)`,
  `comment`, `signature_url`, `signed_at`, `ip_address`, `user_agent`.
- The failing statement is the policy's `aa.approval_id = a.id`, which is a
  **correct join** to `approvals(id)`. The closure file is not wrong; the table is
  missing the column.
- Same root class as the other 15, and the largest instance: 9 columns, not 1. A
  blind single `ADD COLUMN` would not clear it.
- **Security consequence.** `approval_actions` is the approval engine's action
  ledger. On production it cannot record an approver, a step, an action, a comment
  or a signature — every write that supplies those fails. 0 rows, so no historical
  loss. But the separation-of-duties trail this closure exists to protect has had
  nowhere to be written. That is a finding in its own right, separate from the halt.
- Row count 0, so the `NOT NULL` columns can be added directly.

## Corrections to earlier claims

- **"18 migration failures" is imprecise.** It is 16 real + 2 replica artifacts.
- **"several absent columns" understated it.** All 16 are individually accounted
  for above, with production evidence per row. The largest single gap is
  `approval_actions` at 9 missing columns, not 1.
- **I corrected my own mis-attribution.** My first draft of this inventory called
  `approvals.approval_id` a column-name error in the closure file I edited. That was
  wrong. `approvals` is complete; `approval_actions` is missing 9 columns; the
  closure's `aa.approval_id = a.id` is a correct join. The closure file is not at
  fault. I checked the actual production column list before letting the claim stand.
- The previous session's **"58/58 applied, 0 aborts" remains retracted.** The
  documented rehearsal recreates drift on a full-chain database where these modern
  shapes exist, so 15 of 16 aborts cannot occur there.

## What this changes about the repair

Repairing these is **not** "add a few columns". For 15 of 16 the column is absent
from the repository's schema definition entirely, so the repair is to make the
column's creation idempotent and additive at the point of use — the established
pattern already used for `business_events.updated_at` and the `zzzz` reconcile
files. It must preserve tenant isolation, authorization checks, financial-audit
behaviour and security-definer restrictions; none of the 16 repairs should remove
or relax a control to make the plan advance.

Two items require an owner decision before repair, because they are scope, not
mechanics:

1. `staff.functional_role_id` — depends on `027`, which is outside the plan and the
   approval. Add the column additively and keep the privacy REVOKE, or defer the
   whole file?
2. `approval_actions` — 9 columns missing. Add them additively (row count 0, so
   `NOT NULL` is safe), then verify the closure policy enforces what it claims.
   No column-name correction is needed: the closure file is correct.

## Trigger controls (P1, unchanged)

`convergence_plan.json` has no trigger kind. `enforce_subscription_checkout_rate_limit`
and `reject_goods_receipt_mutation` exist on a full chain with correct attachments
but are ABSENT after the plan, because `20260914195000` and `20261020183000` are
outside the set. Their required status is an owner decision; the plan and verifier
need a trigger kind either way.

## Reproducing this

    pg_dump "$SUPABASE_DB_URL" --schema-only --no-owner --no-privileges \
        --schema=public --schema=auth --schema=storage > prod_schema.sql
    # restore into postgres:15 AFTER reconciling tests/database/ci_shim.sql
    # (storage.buckets and invites must match production, or you get 2 false aborts)

Per-migration error logs: `.artifacts/cl12/errors/*.log`
Production evidence: `.artifacts/cl12/production-evidence.txt`
