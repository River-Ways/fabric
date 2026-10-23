# Production-equivalent upgrade rehearsal: 8 of 23 reviewed migrations fail

The reviewer's concern was that the reviewed convergence plan is incomplete and
could fail during production execution. That concern is now confirmed by
execution, not inference. This document records the rehearsal, its
production-equivalent baseline, and the defects it exposes.

## Method

A rehearsal is only as good as its baseline. Two earlier versions of
`rehearse_convergence_upgrade.sh` modelled production drift by hand, from the
plan's own record, and both were **wrong**:

- the first created `data_exports_insert` and `data_exports_update` policies
  that do not exist in production, then asserted on their absence;
- the drift list was the plan's 16 columns, which is the plan describing itself.

Modelling production from the plan cannot test the plan. So the baseline was
rebuilt from production itself:

```
pg_dump "$SUPABASE_DB_URL" --schema-only --schema=public --schema=storage --schema=auth
```

restored into a local PostgreSQL **17.11** cluster (production is **17.6**; the
reviewer's earlier reference to PG 15 does not match this project). Supabase
roles and the `extensions`/`private` schemas are pre-created, with pgcrypto,
uuid-ossp and postgis — the extensions production actually uses.

Restore fidelity against live production:

| Object class | Restored | Production |
|---|---|---|
| relations (public) | **545** | **545** |
| functions (public) | 655 | 641 |
| RLS policies (public) | 1291 | 1295 |

545 of 545 relations and 99.7% of policies. The residual is `private.*`
function errors and schema-create ordering, none of which touch the objects
under test. This is a faithful baseline.

## Result

### Fresh-database path: sound

All **490 migrations apply cleanly** to a fresh database (`tests/database/ci_shim.sql`
then the sorted migration list), 0 failures. The 479-migration rehearsal the
developer reported is corroborated and the fresh path is not in question.

### Upgrade path: 8 of the 23 reviewed migrations fail

Applying only the reviewed set to the production-equivalent baseline:

```
FAIL [ 2] 20260914190000_harden_mass_assignment_column_privileges.sql
FAIL [12] zzzc_my_security_events.sql
FAIL [16] zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql
FAIL [17] zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql
FAIL [18] zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql
FAIL [21] zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql
FAIL [22] zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payments_ledger_column_closure.sql
FAIL [23] zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql
```

Two of these are **security-critical closures**: the tenant-RPC authorization
closure and the privileged-function exposure closure. Both fail. A convergence
operation that half-applies the security closures is worse than one that
applies none, because it leaves the operator believing authorization is closed.

Representative root causes, each verified:

- **`teams.code` does not exist in production.** Migration 2 grants
  `INSERT (name, code, ...)` on `teams`; production's `teams` has no `code`,
  `lead_id` or `description` column. `039_operations_backbone.sql:48` creates
  them, so production never received that file's later revisions.
- **`staff.functional_role_id` does not exist in production.**
  `027_functional_roles.sql:229` adds it. Production has 027's *tables*
  (`functional_roles`, `functional_role_tools`, `staff_functional_roles`) but
  not the column appended later to the same file. The two states are from
  different revisions of the same migration.
- **`security_audit_log` does not exist in production.** `zzzc_my_security_events.sql`
  reads it; production has `audit_logs` instead. Confirmed by direct query.

The pattern is the same in each case: the reviewed set was validated against a
fresh database, where 490 migrations run in order and produce the schema the
migrations intend. Production does not have that schema. The plan repairs
forward from a state that is not production's.

## Two post-apply defects the set does not catch

The rehearsal's step-4 assertions found two problems that survive a *successful*
apply:

1. **`demand_funnel` is now overloaded.** The plan targets `demand_funnel`;
   production has no `demand_funnel` at all, so the closure creates a second
   overload — `demand_funnel()` alongside the new
   `demand_funnel(p_business, p_from, p_to)`. Overload ambiguity on an RPC is a
   correctness and authorization hazard, not a cosmetic one.
2. **`my_security_events` is still absent** after its migration is applied,
   because that migration depends on `security_audit_log`, which production
   lacks. The plan reports it as repaired.

## The drift is far larger than the plan records

Comparing the fresh schema (what migrations intend) to production (what exists):

| Measure | Count |
|---|---|
| Columns present in fresh, absent in production | **1,048** |
| Columns the plan records as drifted | 16 |
| Contract objects absent from production (direct read) | **139** |
| Contract objects the plan repairs | 15 |
| Closure targets absent from production | **14 of 15** |

1,048 drifted columns against the plan's 16. 139 absent objects against the
plan's 15. Of the 15 closure targets, only `save_meeting_decision` exists in
production — and it exists in the *stale 3-arg* form the closure is meant to
replace. Every other target is absent.

The plan is not a convergence plan for this production database. It is a
convergence plan for a database that received the migrations in order, which
production is not.

## Verdict

- **Fresh-database convergence:** verified sound (490/490).
- **Production upgrade safety:** **not established, and the reviewed set does
  not apply.** 8 of 23 migrations fail; two are security closures.
- **Plan completeness:** **materially incomplete.** It repairs 15 of 139 absent
  objects and 16 of 1,048 drifted columns.
- **Applying this set to production:** would fail partway through, leaving the
  database in a partially-converged state with some security closures applied
  and others not. **This must not be attempted.**

## What this changes about the release decision

The reviewer's judgement was correct and can now be stated as a measured result
rather than a concern. The paid-ads NO-GO does not rest on the earlier test
failures or on CI runner availability — those were always recoverable. It rests
on this: the one operation that stands between the release candidate and a
working production database has been shown to fail on a faithful copy of
production, and the plan that would perform it is scoped to roughly a tenth of
the drift that actually exists.

The next step is not to reorder the plan or add the three omitted closures.
It is to **regenerate the plan from production's real state** — the 139-object
and 1,048-column inventories above — and rehearse that against this same
baseline until it applies cleanly and the assertions in steps 4 and 5 pass.
