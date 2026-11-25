# Privilege separation for the production convergence apply

**Status:** design. Nothing here has been executed against production.
Production writes are frozen; this document specifies how the apply should be
performed when the owner authorises it.

**Why this exists.** The convergence apply is a schema change to a live,
customer-facing database. Running it as the database owner (`postgres`) or with
the service-role key means a mistake — a bad `WHERE`, a dropped policy, a
truncated table — lands with no second pair of eyes and no permission that could
have stopped it. The apply needs to be split so that the two things that must
never combine, *reading the current state* and *deciding to write*, are held by
different credentials.

## The three roles

| role | credential | can | cannot |
| --- | --- | --- | --- |
| **probe** | publishable key over PostgREST, or a `BEGIN READ ONLY` session | read contract objects, columns, policies, RPC signatures | any write, any DDL |
| **apply** | a dedicated migration role | DDL in `public`, `storage`, `cron` | `TRUNCATE` on tenant tables, write to `auth.*`, `vault.*` |
| **admin** | owner-held, used interactively | grant/revoke, create roles, restore from backup | — |

The probe role already exists and is already in use:
`scripts/prod_ro_query.sh` wraps every statement in `BEGIN READ ONLY` / `ROLLBACK`,
which PostgreSQL enforces server-side. That guard is not advisory — a write
inside it raises. It is also deliberately not `PGOPTIONS=default_transaction_read_only`,
because the Supabase pooler drops that setting (verified 2026-10-22: a `CREATE
TABLE` through the pooler with the setting on still succeeded).

## Why the apply must not run as the owner

The migration chain contains statements whose blast radius is the whole database:

- `041_business_insert_policy.sql` — `GRANT ALL ON businesses, staff,
  business_branding, user_xp TO postgres, anon, authenticated, service_role`.
  `ALL` includes `TRUNCATE`, and **`TRUNCATE` is not subject to row-level
  security**. As owner this is inert; the danger is what it hands to the roles
  below.
- `998_create_all_missing_tables.sql` — `GRANT EXECUTE ON ALL FUNCTIONS IN
  SCHEMA public TO authenticated`, which is why every `REVOKE` in a
  timestamped migration is undone and only a `zz…`-prefixed closure survives.
- the `zz…` closures themselves — they `DROP POLICY` and `REVOKE`. Correct, but
  they are the statements that must not run against the wrong database.

A dedicated apply role that is **not** a superuser and **not** the owner cannot
`TRUNCATE` a table it was not granted on, cannot touch `auth.users`, and cannot
disable RLS. That is the whole point: the permission set is the last guard when
a migration is wrong.

## The role

```sql
-- Run once, as admin, before the first convergence apply.
CREATE ROLE avenize_migrator LOGIN PASSWORD '<generated>' NOINHERIT;
GRANT USAGE ON SCHEMA public, storage, cron TO avenize_migrator;
GRANT CREATE ON SCHEMA public TO avenize_migrator;      -- CREATE OR REPLACE FUNCTION
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO avenize_migrator;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO avenize_migrator;
-- Deliberately NOT granted:
--   TRUNCATE            (041 grants it to anon; the migrator must not hold it)
--   anything on auth.*  (GoTrue owns that schema)
--   anything on vault.* (secrets)
--   BYPASSRLS           (a migration that needs it is a migration to review)
ALTER ROLE avenize_migrator SET search_path = public, storage, cron;
```

Notes that matter:

- `NOINHERIT` is intentional. The role holds exactly its own grants, so a
  future `GRANT ... TO avenize_migrator` cannot silently widen it through
  membership.
- `CREATE OR REPLACE FUNCTION` needs `CREATE` on the schema **and** ownership of
  the existing function. Most of these functions are owned by `postgres`, so
  either the objects are reassigned to the migrator during a one-time admin
  step, or the migrator is granted membership in a role that owns them. The
  simplest correct choice is to reassign the `public` schema objects to
  `avenize_migrator` as part of the same one-time admin step.
- `BYPASSRLS` is refused on purpose. A migration that cannot complete without
  it is telling you it intends to read or write across tenants; that is a review
  event, not a permission to grant.

## The ordering constraint this protects

The single most important ordering fact for this apply:

> Applying the convergence set **without** the public-booking closure first can
> turn a currently-masked cross-tenant leak into a live one.

Today a live anon read of `services` returns `42501 permission denied for
function get_current_staff`, because anon lacks EXECUTE on that function, so the
permissive `OR is_active = TRUE` branch never gets to widen the result. That is
an accident of grant state, not a control. The moment a migration grants
`get_current_staff()` to `anon` — and `20260825180000_live_gaps_repair.sql` does
exactly that — the predicate evaluates and anon reads every tenant's active
services and every tenant's appointment notes.

The booking closure sorts last (`zz…`), so filename order already applies it
last. The risk is a *partial* apply that stops before reaching it. The fix is
that the closure is now a **required member** of the approved set: the validator
refuses a plan without it (`scripts/validate_convergence_plan.py`, exit 11), so
a set that omits it cannot be applied at all.

## Empirical proof of the ordering hazard

Run on the two candidates, both replayed from scratch on `postgres:15`, then
`GRANT EXECUTE ON FUNCTION public.get_current_staff() TO anon` applied to
simulate what `20260825180000_live_gaps_repair.sql` does. This is the unmasked
state.

| candidate | with the unmasking grant, read as `anon` | result |
| --- | --- | --- |
| release (490) | `SELECT count(*) FROM public.services` | **2** |
| | `SELECT count(*) FROM public.appointments` | **2** |
| | `SELECT count(DISTINCT business_id) FROM public.services` | **2 tenants** |
| merged | `SELECT count(*) FROM public.services` | `ERROR: permission denied for table services` |

The release candidate leaks two tenants' active services and two tenants'
appointment notes to an anonymous caller once the grant lands. The merged
candidate denies the read even with the grant applied, because the closure
removed the policy and revoked anon per-verb rather than relying on the grant
state.

This is why the closure is a **required member** of the approved apply set and
not merely a nice-to-have: the difference between the two rows above is whether
one file is in the set.

## Procedure

1. **Backup.** `pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump`
   then `pg_restore --list avenize-pre-convergence.dump` to prove it loads.
   `BACKUP_CONFIRMED=yes` is an acknowledgement, not proof.
2. **Probe** (read-only, probe role). `scripts/probe_convergence_state.py` and
   `scripts/verify_production_columns.py` against live. Regenerate the drift
   report.
3. **Regenerate and re-approve** the plan against that report.
   `scripts/plan_migration_convergence.py` then
   `scripts/approve_convergence_plan.py`. The validator must accept it; today it
   refuses the committed plan (see below).
4. **Rehearse** against a restored copy of production, not a fresh database.
   `scripts/rehearse_convergence_from_live.sh`. A migration that succeeds on an
   empty database can still conflict with hand-managed production objects or
   with real data.
5. **Apply** as `avenize_migrator`, not as owner:
   `SUPABASE_DB_URL='postgresql://avenize_migrator:…@…' BACKUP_CONFIRMED=yes
   scripts/apply_convergence_plan.sh`.
   The script is fail-closed: a validation failure, a drift since review, a
   missing `BACKUP_CONFIRMED`, or an ALTER-before-CREATE ordering hazard each
   exit nonzero with nothing applied. `--single-transaction` makes each file
   atomic, and the ledger distinguishes a rolled-back SQL error (psql exit 3)
   from a lost connection (indeterminate).
6. **Verify.** `scripts/verify_live_db.sh` then
   `APP_URL=https://app.avenize.com scripts/verify-production.sh`, and re-run
   the leak probe to confirm anon is denied.

## What is blocked right now

The committed `convergence_plan.approved.json` is **stale and must not be
applied**. The validator refuses it, naming six required repairs it omits:

```
zz…_function_privilege_closure.sql
zz…_payment_entitlement_schema_closure.sql
zz…_create_audit_event_not_null_closure.sql
zz…_public_booking_tenant_isolation.sql          (added this session)
zz…_account_deletion_cron_auth_rpc_closure.sql   (added this session)
20261022090000_account_deletion_scheduler_auth_repair.sql (added this session)
```

The first three were already missing before this session's change, so the
committed plan would never have passed its own validator. Regenerating it needs
a live drift report, which needs owner-approved read access.

## Status

| step | state |
| --- | --- |
| role design | designed (this document) |
| role created on live | **NOT DONE** — needs admin credential |
| plan regenerated | **BLOCKED** — needs live read access |
| rehearsal against production copy | **BLOCKED** — needs a production dump |
| apply | **BLOCKED** — production freeze, by owner instruction |
