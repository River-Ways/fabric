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
   Persisted to `/workspace/backups/prodshape/prod_schema.sql`.
2. Restored it into an isolated database, with Supabase roles, schemas and
   PostGIS provisioned first.
3. Confirmed the restore is faithful: **0 of 99 remaining errors touch `public`**.
   They are confined to platform-managed schemas (`auth`, `vault`, `cron`, `net`)
   that Supabase provides and a stock image does not.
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

## Correction: one of the seven is an artifact, not a defect

An earlier draft of this document listed `lifecycle_configuration` as a real
production gap. **That was wrong, and I am correcting it.**

`lifecycle_configuration` is a column on **`storage.buckets`**, which Supabase
provisions. Production has it:

```
production storage.buckets:
  id,name,owner,created_at,updated_at,public,avif_autodetection,file_size_limit,
  allowed_mime_types,owner_id,type,versioning_status,lifecycle_configuration,
  lifecycle_configuration_generation

my restore storage.buckets:
  id,name,owner,public,avif_autodetection,file_size_limit,allowed_mime_types,
  created_at,updated_at
```

My restore lacks it because the stock image's `storage.buckets` was created
before the dump was replayed, so the platform columns were skipped. The trigger
`storage.protect_bucket_control_columns` then raised
`record "new" has no field "lifecycle_configuration"` on the repair set's
`INSERT INTO storage.buckets`. That is a rehearsal-environment artifact.

The original misreading came from a schema-scoped query: I looked for
`lifecycle_configuration` under `table_schema = 'public'`, but it lives in
`storage`. Scoping a check to the wrong schema produced a false positive. The
other five objects are all `public`-schema objects, so those checks were valid.

## The six real defects

Each remaining failing object was checked against **live production** read-only
and against my pristine restore. Both agree exactly:

| Object | Production | Restore | Verdict |
|---|---|---|---|
| `teams.code` | absent | absent | **real** |
| `staff.functional_role_id` | absent | absent | **real** |
| `public.security_audit_log` | absent | absent | **real** |
| `enforce_subscription_checkout_rate_limit()` | absent | absent | **real** |
| `cost_governor_resolve_plan()` | absent | absent | **real** |
| `lifecycle_configuration` | **present** | absent | artifact - not a defect |

Probes for alternates under any name also came back empty: no `%audit%` table
resembling `security_audit_log`, no other `%rate_limit%` function covering the
checkout guard, and only `cost_governor` (not `cost_governor_resolve_plan`).

`teams` in production is `id, business_id, department_id, name, color,
is_active, created_at` - it lacks `code`, `lead_id`, `description` and
`updated_at`, all four of which `039_operations_backbone.sql` declares.

## The apply set is not self-contained

Each real missing object is created by a migration **outside** the bounded set:

| Missing object | Declared in | In the apply set |
|---|---|---|
| `teams.code` | `039_operations_backbone.sql` | no |
| `staff.functional_role_id` | `001_initial_schema.sql`, `041_business_insert_policy.sql` | no |
| `security_audit_log` | `20260901000000_security_canonical_tables.sql` | no |
| `enforce_subscription_checkout_rate_limit()` | `20260914195000_harden_payment_checkout_rate_limit.sql` | no |
| `cost_governor_resolve_plan()` | `20260824170000_cost_governor.sql` | no |

The union of every set in `convergence_plan.json`
(`bounded_replay_set`, `closure_migration_set`, `derived_apply_set`,
`forward_repair_set`, `repair_migration_set`, `boundary_closure_migration_set`)
is exactly the 29 in `reviewed_apply_set`. No other set supplies the
prerequisites, so the gap cannot be closed by choosing a different existing set.

## Root cause of the blind spot: the contract has no columns

`production_contract.json` records 543 table entries, and **none of them carries
a `columns` key**. Tables are verified by name only. Functions are verified by
name and signature; tables are not verified by shape.

Measured drift, comparing the fresh 494-migration build against production:

| Direction | Count |
|---|---|
| columns the chain declares, absent from production | **1401** |
| columns production has, never declared by the chain | **604** |

Fresh build: 549 tables, 7173 columns. Production: 545 tables, 6376 columns.

Worst affected tables (columns the chain declares, missing in production):
`notification_preferences` 49, `business_branding` 39, `events` 32,
`performance_reviews` 28, `user_engagement` 22, `user_learning` 22,
`reporting_channels` 22, `assets` 22, `reporting_structure` 21, `payments` 20.

Consequences:

- A fresh install reports 1217/1217 "OK" even though production and a fresh
  build differ on 2005 columns.
- The bounded apply set passes its own contract check while depending on columns
  that production does not have.
- The `shadowed_column_repair` generator keys on **duplicate**
  `CREATE TABLE IF NOT EXISTS` declarations. `teams` is declared exactly once, so
  it is not a "shadowed" case and the generator never flagged it - even though
  production's `teams` came from an older definition and is missing columns.

## New tooling: column-level contract verification

`scripts/verify_column_contract.py` closes the gap. It captures the column shape
of every public table and verifies any target against it, distinguishing
`missing` (contract requires, target lacks - the direction that broke the apply
set) from `extra` (target has, contract unknown).

Both controls were run:

| Control | Setup | Result |
|---|---|---|
| Negative | production-shaped DB vs fresh-build column contract | **FAIL, exit 1**, 1401 missing |
| Positive | restored DB vs contract captured from production | **PASS, exit 0**, 0 missing, 0 extra |

The negative control is the one that matters: a missing required column cannot
pass certification. `supabase/contract/production_columns.json` now records the
production column contract (545 tables, 6376 columns).

## Atomicity makes the failure mode worse, not better

Applying this set with plain `-f` (as the rehearsal script did before the earlier
correction) commits each file's partial work. A mid-set abort would leave
production half-migrated with no rollback point. The `--single-transaction` per
file used here at least keeps each file atomic, but the set as a whole is not.

## Conclusion

The bounded apply set, as reviewed, **cannot be applied to production**. It
aborts on `20260914190000_harden_mass_assignment_column_privileges.sql`, the
second file, on `teams.code`. Five real prerequisites are missing, none of them
supplied by any set in the plan. One of the seven observed failures
(`lifecycle_configuration`) is a rehearsal artifact and is excluded.

The contract needs column-level granularity to detect this class of drift, and
the plan needs regeneration against a production-shaped baseline rather than a
fresh-install baseline.

CL-12 / CL-53 remain **OPEN, P0**. Paid ads remain **NO-GO**.

---

# Addendum: post-convergence state and frontend impact

The section above reports where the set *aborts*. This addendum answers the more
useful question: if the six prerequisites were supplied, what would production
look like, and what would still be broken?

## Method

Applied the full 29-migration set to the pristine production-shaped database,
continuing past each failure. Result was identical to the aborting run:
`ok=22 n=29`, the same seven files. Snapshotted the resulting 6699 columns
(`/workspace/backups/prodshape/post_apply_columns.txt`) and diffed against the
production column contract.

## The repair migrations do work where they run

This is worth stating plainly, because it means the plan is largely sound and
the failure is one of ordering and prerequisites rather than of intent:

| Table | Production before | After the set |
|---|---|---|
| `cost_centers` | `id, business_id, created_at` | `id, business_id, created_at, code, description, manager_id, name` |
| `business_branding` | no `address` | `address` present |
| `demand_activity` | `id, business_id, created_at` | `id, business_id, created_at, lead_id, action, entity_type, entity_id, details` |

These repairs come from `20261008200500_shadowed_column_repair.sql` and
`20261016120000_convergence_residual_column_repair.sql`, both of which are in the
apply set and both of which the frontend depends on:

- `src/pages/Budgets.tsx` selects `id, name, code` from `cost_centers`
- `src/lib/PDFGenerator.ts` selects `custom_name, custom_tagline, address, website, email, phone` from `business_branding`
- `src/lib/demand.ts` selects `action, entity_type, entity_id, details, created_at` from `demand_activity`

So without the set, those three screens are already broken against production
today. With it, they work. The set is the fix, not the problem.

## One genuine frontend defect survives the whole convergence

After applying every migration that can run, exactly one frontend select
references a column that does not exist:

```
staff.functional_role_id   <- src/lib/AuthContext.tsx
```

`AuthContext.tsx` is the auth bootstrap. It selects the shared constant
`STAFF_DIRECTORY_COLUMNS` from `src/lib/staffColumns.ts`, which is also used by
`src/pages/People.tsx` and `src/pages/StaffProfile.tsx`.

Production `staff` columns:

```
id, business_id, user_id, name, email, role, created_at, updated_at, full_name,
avatar_url, phone, department, job_title, onboarding_completed, date_of_birth,
is_active, deactivated_at, deactivated_by, deactivation_reason, active,
member_kind, is_beta_tester, bio, hobbies, location, pronouns,
emergency_contact, active_role
```

There is no `functional_role_id`. Production models this relationship through
join tables instead: `staff_functional_roles` and `functional_role_tools` both
carry a `functional_role_id` column; `staff` does not.

The column was added by `027_functional_roles.sql`
(`ALTER TABLE staff ADD COLUMN IF NOT EXISTS functional_role_id UUID REFERENCES
functional_roles(id)`), which is **not** in the apply set and evidently never
reached production.

I verified the failure empirically by running the exact select list from
`staffColumns.ts` against the production-shaped database:

```
ERROR:  column "functional_role_id" does not exist
```

Severity is bounded, and I want to be accurate rather than alarming about it.
`AuthContext.tsx` has a deliberate fallback: membership is resolved first through
a SECURITY DEFINER function, and if the detail read fails it constructs a
minimal staff object from session identity. So the user stays authenticated and
keeps their role; profile fields degrade. But every load of that path produces a
console warning, and `People.tsx` and `StaffProfile.tsx` have no such fallback.

This needs a decision, not a guess: either add the column with a backfill from
`staff_functional_roles`, or change the frontend to read through the join. The
right answer depends on whether the column was meant to be authoritative, which
is an owner call.

## `teams` is the other unaddressed family

The two `teams` failures share one cause. Production `teams` is
`id, business_id, department_id, name, color, is_active, created_at`; it lacks
`code`, `lead_id`, `description` and `updated_at`, all declared by
`039_operations_backbone.sql`.

`src/pages/Departments.tsx` writes `code` and `description` to `teams`:

```js
name: formData.name,
code: formData.code || null,
description: formData.description || null,
```

No migration anywhere in the chain adds `teams.code`. The two migrations that
fail do not create it; they only `GRANT` on it. So the repair needs to create the
columns, and then the GRANT statements will succeed.

## Corrected prerequisite list

Five real prerequisites, replacing the six in the section above:

| # | Prerequisite | Needed by |
|---|---|---|
| 1 | `teams.code`, `teams.lead_id`, `teams.description`, `teams.updated_at` | `20260914190000`, `zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure` |
| 2 | `staff.functional_role_id` | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy` |
| 3 | `public.security_audit_log` | `zzzc_my_security_events` |
| 4 | `enforce_subscription_checkout_rate_limit()` | `...function_privilege_closure` |
| 5 | `cost_governor_resolve_plan(uuid)` | `...privileged_function_exposure_closure` |

## Two false positives to exclude

Both came from the same mistake on my part: scoping a check to the wrong schema,
or to the wrong object.

1. **`lifecycle_configuration`** - a Supabase platform column on
   `storage.buckets`. Production has it; my restore lost it. Rehearsal artifact.
2. **`demand_activity`, `business_branding`, `cost_centers`** - these appeared to
   be missing in an early frontend scan. They are not missing after convergence;
   they are repaired by the set. My first scan compared the frontend against
   *pre*-apply production and against a name-only match, which double-counted.
   The corrected scan strips join syntax (`staff:staff(id, full_name)`) and
   compares against the post-apply snapshot. That is the scan reported here.

Recording these matters as much as the real findings. A verification pass that
reports phantom problems wastes owner time and erodes trust in the real ones.

## Bottom line

The convergence plan is close to correct. It fails on the second file for want of
five prerequisites, none of which any set in the plan supplies. Its own repair
migrations are sound and are the only thing standing between production and three
already-broken screens. One genuine frontend defect,
`staff.functional_role_id`, survives even a complete convergence and needs an
owner decision.
