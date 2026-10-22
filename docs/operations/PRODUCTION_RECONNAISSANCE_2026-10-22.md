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
