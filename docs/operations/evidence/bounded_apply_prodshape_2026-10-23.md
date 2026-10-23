# Bounded apply set against a production-shaped database

Date: 2026-10-23. Candidate: `reconcile/final-candidate`.
Environment: `postgres:17` (PostgreSQL 17.11) plus PostGIS, isolated database,
**no production writes**. All production reads used
`SET default_transaction_read_only = on`.

This is the rehearsal the earlier reports were missing. A fresh install proves
the chain composes; it does **not** prove the bounded apply set is safe against a
database that already exists. This run tested the second case.

## Method

1. `pg_dump --schema-only --no-owner` against production, read-only. Captured
   587 tables, 706 functions, 1334 policies, 3434 ACL statements, 3.5 MB.
2. Restored it into an isolated database, with Supabase roles, schemas and
   PostGIS provisioned first.
3. Confirmed the restore is faithful: **0 of 99 remaining errors touch `public`**.
   They are confined to platform-managed schemas (`auth`, `vault`, `cron`, `net`)
   that Supabase provides and a stock image does not. The restored `public`
   schema holds 537 tables, 655 functions, 1295 policies, 265 triggers.
4. Snapshotted pre-state: 655 functions with ACLs, 1329 policies, 6376 columns,
   265 triggers.
5. Applied the reviewed 29-migration bounded apply set, `ON_ERROR_STOP=1` with
   `--single-transaction` per file.

## Result: 22 of 29 applied, 7 failed

| Migration | Error |
|---|---|
| `20260914190000_harden_mass_assignment_column_privileges.sql` | `column "code" of relation "teams" does not exist` |
| `20261008200000_shadowed_schema_column_repair.sql` | `record "new" has no field "lifecycle_configuration"` |
| `zzzc_my_security_events.sql` | `relation "public.security_audit_log" does not exist` |
| `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql` | `column "code" of relation "teams" does not exist` |
| `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | `column "functional_role_id" of relation "staff" does not exist` |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | `function enforce_subscription_checkout_rate_limit() does not exist` |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql` | `function "cost_governor_resolve_plan(uuid)" does not exist` |

## These are real defects, not restore artifacts

Every failing object was checked against **live production** read-only and against
my pristine restore. Both agree exactly:

| Object | Production | Restore | Verdict |
|---|---|---|---|
| `teams.code` | absent | absent | real |
| `staff.functional_role_id` | absent | absent | real |
| `public.security_audit_log` | absent | absent | real |
| `enforce_subscription_checkout_rate_limit()` | absent | absent | real |
| `cost_governor_resolve_plan()` | absent | absent | real |
| `lifecycle_configuration` | absent | absent | real |

Probes for alternates under any name also came back empty: no `%audit%` table
resembling `security_audit_log`, no other `%rate_limit%` function covering the
checkout guard, only `cost_governor` (not `cost_governor_resolve_plan`), and no
`%lifecycle%` column on any candidate table.

`teams` in production is `id, business_id, department_id, name, color,
is_active, created_at` — it lacks `code`, `lead_id`, `description` and
`updated_at`, all four of which `039_operations_backbone.sql` declares.

## The apply set is not self-contained

Each missing object is created by a migration **outside** the bounded set:

| Missing object | Declared in | In the apply set |
|---|---|---|
| `teams.code` | `039_operations_backbone.sql` | no |
| `staff.functional_role_id` | `001_initial_schema.sql`, `041_business_insert_policy.sql` | no |
| `security_audit_log` | `20260901000000_security_canonical_tables.sql` | no |
| `enforce_subscription_checkout_rate_limit()` | `20260914195000_harden_payment_checkout_rate_limit.sql` | no |
| `cost_governor_resolve_plan()` | `20260824170000_cost_governor.sql` | no |
| `lifecycle_configuration` | **no migration declares it at all** | no |

The union of every set in `convergence_plan.json`
(`bounded_replay_set`, `closure_migration_set`, `derived_apply_set`,
`forward_repair_set`, `repair_migration_set`, `boundary_closure_migration_set`)
is exactly the 29 in `reviewed_apply_set`. No other set supplies the
prerequisites, so the gap cannot be closed by choosing a different existing set.

## Root cause of the blind spot: the contract has no columns

`production_contract.json` records 543 table entries, and **none of them carries
a `columns` key**. Tables are verified by name only. Functions are verified by
name and signature; tables are not verified by shape.

Consequences:

- A fresh install reports 1217/1217 "OK" even though production and a fresh
  build differ on many columns.
- The bounded apply set passes its own contract check while depending on columns
  that production does not have.
- The `shadowed_column_repair` generator keys on **duplicate**
  `CREATE TABLE IF NOT EXISTS` declarations. `teams` is declared exactly once, so
  it is not a "shadowed" case and the generator never flagged it — even though
  production's `teams` came from an older definition and is missing columns.

This is why the gap survived earlier verification, and why a production-shaped
rehearsal was necessary rather than optional.

## Atomicity makes the failure mode worse, not better

Applying this set with plain `-f` (as the rehearsal script did before the earlier
correction) commits each file's partial work. A mid-set abort would leave
production half-migrated with no rollback point. The `--single-transaction` per
file used here at least keeps each file atomic, but the set as a whole is not.

## Conclusion

The bounded apply set, as reviewed, **cannot be applied to production**. It
aborts on `20260914190000_harden_mass_assignment_column_privileges.sql`, the
second file. The 29-migration plan needs column-level prerequisites for at least
six objects before it is executable, and `lifecycle_configuration` needs a
decision: either it is a real target with no declaring migration, or it is a
phantom in the repair set.

The contract needs column-level granularity to detect this class of drift, and
the plan needs regeneration against a production-shaped baseline rather than a
fresh-install baseline.

CL-12 / CL-53 remain **OPEN, P0**. Paid ads remain **NO-GO**.
