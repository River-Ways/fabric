# Production reconnaissance (read-only) — 2026-10-22

**Access:** read-only. Every statement ran inside `BEGIN READ ONLY`, which
PostgreSQL enforces server-side. No production object was created, altered or
dropped. The repository is private.

**Target:** project `kgsgqvatyleetyquffya` (eu-north-1 pooler).
`inet_server_addr()` returned an IPv6 address; 13 schemas, 8 extensions
(`pg_cron`, `pg_net`, `pgcrypto`, `postgis`, `supabase_vault`, …).

## A caution about the read-only guard

`PGOPTIONS='-c default_transaction_read_only=on'` **does not work here**. The
Supabase pooler drops `PGOPTIONS`, so the setting is not applied and a write
still succeeds — a `CREATE TABLE` issued this way completed on a first
connection before it was noticed. Use `BEGIN READ ONLY` (enforced server-side,
raises `cannot execute … in a read-only transaction`), and prefer
`scripts/prod_ro_query.sh`, which wraps every statement that way and refuses
mutation-shaped SQL before connecting.

## Migration history

- Production reports **480 applied migrations**; the candidate has **490 files**.
- The raw file diff is **not** the size of the convergence problem and must not
  be read as one. Production's `supabase_migrations.name` column holds the
  *original* name while repository files have since been renamed, so:
  - matching by 14-digit version → **260** spurious "missing" entries
  - matching by name → **345** spurious entries
  - production versions with no candidate file → **417**
- This is why the project converges by **contract** (object level), not by
  replaying the migration table. Do not apply the 490-file chain to production.

## Object-level reconciliation

Compared `supabase/contract/production_contract.json` (543 tables) against live
`pg_class` (545 relations):

- **43** contract objects are absent from live production — not 97.
- **45** live objects are not in the contract.

Both directions are inconsistent, which is expected: the contract is generated
from the *candidate* while production is behind it, so "absent from live" is the
convergence backlog and "not in contract" is largely production-only state.

**43 is a live count, not the reviewed 97.** Reconciling them requires the
contract report regenerated against an approved production source state; that
regeneration is still pending, so the reviewed plan's coverage of these objects
is **not established** here.

## Confirmed live defects (candidate fixes not yet applied)

| Item | Production state | Consequence |
|---|---|---|
| **CL-45** copilot confidentiality | `copilot_messages` carries only `copilot_messages_business_select`, scoped by `business_id IN (SELECT business_id FROM get_current_staff())` — the **business-wide** policy. No recipient-scoped policy. | Any business member can read every colleague's private "Ask Avenize" conversation. Currently **latent**: the table holds **0 rows**. |
| **CL-46** `record_financial_audit` | Live signature is `(p_business_id, p_entity_type, p_entity_id, **p_action**, p_before, p_after, p_metadata)`. The repo declares `p_event_type`. | `CREATE OR REPLACE FUNCTION` cannot rename a parameter — the chain **aborts** here unless the guarded DROP-then-CREATE is used. |
| **CL-47** `demand_funnel` | Only the stale **zero-arg** overload exists. | The canonical 3-arg call renders an empty funnel. |
| **CL-48** `export-business-data` CORS | Deployed artifact reportedly lacked preflight. | Deployment verification pending. |

## CL-49 — the P0 is live, but narrower than the ledger states

`create_invoice` in production takes `p_business_id uuid DEFAULT NULL` **and**
calls `assert_business_access(p_business_id)` as its **first** statement:

```sql
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT * INTO v_staff FROM public.get_current_staff();
```

`assert_business_access` raises `42501` when `p_business_id IS NULL`, so the
documented NULL-means-my-own-business contract is unreachable — the CL-49 defect
is **live in production**.

Two corrections to the recorded blast radius:

- **2** functions carry both the guard and a `DEFAULT NULL` parameter
  (`create_invoice`, `record_invoice_payment`), not 17.
- `is_scheduler_context` **does not exist** in production (0 functions reference
  it), so the "scheduler escape hatch defeated" consequence has no live basis.
- **Neither affected function is actually called with NULL.**
  `src/pages/FinanceNigeria.tsx` passes `p_business_id: staff.business_id` at
  both call sites (lines 203 and 249). The reachable break is therefore limited
  to a caller that omits the argument.

## Convergence hazard found in the candidate

`zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql` ends with
an **unguarded** `ALTER TABLE public.business_entitlements ALTER COLUMN feature
DROP NOT NULL`.

Production has **no** `feature` column on `business_entitlements` — its columns
are `id, business_id, plan, features, team_limit, storage_limit_mb, created_at,
updated_at, trial_ends_at, trial_started_at`. The column is created only by
`20261008200500_shadowed_column_repair.sql:132`.

So the closure is safe **only if** `20261008200500` precedes it. If it were
applied without that migration the statement raises `42703` and aborts the
closure. This is a real ordering dependency that the bounded apply set must
respect; it is worth an explicit preflight assertion rather than relying on
ordering.

## The reviewed convergence plan is STALE — and it omits the payment fix

`scripts/apply_convergence_plan.sh --dry-run` refuses to proceed:

```
ERROR: reviewed set omits security-critical repair migration(s):
  ['zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql',
   'zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql',
   'zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql']
```

So the 23-entry reviewed set is missing **three** security-critical repairs,
including `…_payment_entitlement_schema_closure.sql` — the one that adds
`payments.idempotency_key` and `payments.reconciled_at/_by`. Without it the
settlement RPCs raise `42703` and a verified Paystack payment cannot be
recorded.

That is the single most consequential item in this report: the reviewed plan
does **not** contain the fix for the payment-recording defect, while the same
closure also carries the `business_entitlements.feature` ordering hazard above.

Reconciling the 23-entry approved snapshot to the corrected 26-entry set and
re-approving it is a **prerequisite** to any authorized apply. The plan was not
regenerated or re-approved here, and nothing was applied.

## New preflight: `check_convergence_order_dependencies.py`

Because ordering was load-bearing but unchecked, a static checker was added. It
reads each migration, records which (table, column) pairs are created and which
are altered, and fails closed if any file alters a column that a
later-in-the-set file creates. `information_schema.columns`-guarded ALTERs are
excluded, since they cannot raise `42703`.

Measured results:

| Input | Result |
|---|---|
| 23-entry approved set | pass |
| corrected 26-entry set | pass |
| whole 490-file chain | pass (3 guarded ALTERs excluded) |
| closure ordered **before** its creator | **FAIL**, names `business_entitlements.feature` |
| same two files, corrected order | pass |

The last two rows are the negative control: the checker catches the real hazard
and is not satisfied by a checker that rejects everything. It is wired into
`apply_convergence_plan.sh` as a fail-closed preflight (exit 4) and into
`test_convergence_guards.sh` (32 guards pass, was 27).

## Addendum — a caution about this session's evidence

While reaching production, `SUPABASE_DB_URL` had been exported earlier in the
same shell session to point at a **local** container for a test run, and that
value persisted. A first round of "production" queries therefore hit the local
PostgreSQL container, which presented as a Supabase-like database with 4
schemas and only `plpgsql`, and an unguarded `CREATE TABLE` succeeded against it.
Those early observations — the missing `vault` schema and the "not a genuine
Supabase project" conclusion — were an artifact of that mix-up and are
**withdrawn**.

Every finding retained above was re-measured after clearing the override and
confirming the live target (`inet_server_addr()` returned a remote IPv6 address;
13 schemas; 8 extensions). The two probe tables created during the mix-up were
verified absent from real production.
