# Pre-ads candidate reconciliation — 2026-10-22

**Status:** two competing candidates reconciled into one. Advertising gate
unchanged: **NO-GO**. Production freeze active; every check here was local or
read-only.

## Why this document exists

Two branches both called themselves the pre-ads release candidate, as **siblings**
off the same merge-base `a31bba7b`. Each was missing work the other had, and
each carried a different migration count. A release certificate cannot be
assembled from either one alone.

| candidate | SHA | migrations | merge-base |
| --- | --- | --- | --- |
| `release/pre-ads-final-certification` | `81395a8b` | **490** | `a31bba7b` |
| `reconcile/pre-ads-final-certification` | `46f8f73a` | **493** | `a31bba7b` |
| `fix/org-unit-write-boundary-convergence` (PR #592) | `b33e87d7` | 487 | — |

`origin/fix-592` and `origin/main` are both **ancestors** of the release
candidate, so it is a linear superset of them. The reconcile candidate is a
sibling: neither is an ancestor of the other.

The owner's 490 figure is the release candidate; the 487 figure was this
branch. Both were accurate — they were measuring different trees.

## What each candidate had that the other lacked

**release (490) had:**
- `81395a8b` — the fail-closed **ALTER-before-CREATE ordering preflight**
  (`scripts/check_convergence_order_dependencies.py`), which catches a
  convergence apply set whose `ALTER` runs before the `CREATE` that defines the
  column. Without it the payment-entitlement closure is silently ordered wrong.
- `c5fb25f7` — the read-only production reconnaissance findings.

**reconcile (493) had:**
- `230a7699` — **public-booking cross-tenant leak closure** (see below) and the
  account-deletion scheduler auth repair.
- `57b754ba` — browser-storage gate + its local-CI parity gap.

Neither was complete. This merge takes the release-side commits onto the
security-fixed candidate.

## The P0 this reconciliation found

`043_signatures_appointments_schema.sql` ships two RLS predicates that hold for
**every** role:

```sql
CREATE POLICY "services_business_select" ON public.services
  FOR SELECT USING (business_id = (SELECT business_id FROM public.get_current_staff())
                     OR is_active = TRUE);
CREATE POLICY "appointments_public_select_by_ref" ON public.appointments
  FOR SELECT USING (booking_reference IS NOT NULL);
```

Neither predicate can identify a caller: anon has no staff row, so the first
disjunct is false and `OR is_active = TRUE` carries the whole decision; and
`booking_reference IS NOT NULL` is true for every real booking.
`041_business_insert_policy.sql` additionally leaves `GRANT ALL ... TO anon` on
`businesses` and `staff`, which includes `TRUNCATE` — and TRUNCATE is not
subject to row-level security at all.

**Measured on fresh replays of each chain** (two businesses, two services, two
appointments; then read as `anon`):

| candidate | anon SELECT on `services` | anon SELECT on `appointments` | rows visible | tenants visible | verdict |
| --- | --- | --- | --- | --- | --- |
| release (490) | `t` | `t` | 2 services, 2 appointments | **2** | **LEAKS** |
| reconcile (493) | `f` | `f` | `permission denied` | — | CLOSED |
| merged | `f` | `f` | `permission denied` | — | CLOSED |

So the release candidate, if shipped as-is, would expose every tenant's active
services and every tenant's appointment notes — including other customers'
notes — to any anonymous caller holding the publishable key.

The fix is the reconcile-side closure
(`zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql`),
which is correct in shape: it drops the permissive policies, revokes anon
per-verb, and moves the public read onto a `SECURITY DEFINER` RPC parameterised
by the business being booked (the same shape `book_appointment_by_slug` already
uses for the write path).

### Is this leak live?

Not exploitable on live **today**, but for an accidental reason. A live anon
read returns:

```
42501  permission denied for function get_current_staff
```

The permissive policy cannot even be evaluated because anon lacks EXECUTE on
`get_current_staff` — the `OR is_active` branch never gets the chance to widen
the result. **That protection is a migration away from disappearing:**
`20260825180000_live_gaps_repair.sql` grants `get_current_staff()` to `anon`.
The convergence apply set is exactly a set of migrations of that kind. Applying
it without the reconcile-side closure first would turn a currently-masked leak
into a live one. This ordering constraint is the single most important thing in
this document.

## Merged candidate

Commit `744555d0` on branch `merge-test` (worktree `/tmp/wt-merge`):
`46f8f73a` + cherry-picked `81395a8b`, `c5fb25f7`.

One conflict: `docs/operations/PRODUCTION_RECONNAISSANCE_2026-10-22.md` exists
only on the release side and the cherry-pick reported modify/delete. Kept the
release version.

**Verified on a fresh `postgres:15`:**
- chain applies **493/493, 0 failed**
- anon SELECT denied on both tables; the leak test that measures 2 tenants on
  the release candidate measures *permission denied* here
- CL-49 closure applied: `create_invoice` carries the
  `COALESCE(p_business_id, ...)` guard (`still_has_raw_guard = 0`)
- convergence preflight present; reconnaissance doc present

- **full local gate matrix: 30 PASS / 0 FAIL / 0 BLOCKED**; unit suite
  **1659 passed**; migrations apply gate PASS (evidence in
  `.artifacts/local-ci/`)

## Commits on the merged candidate

| SHA | what |
| --- | --- |
| `744555d0` | merge release's convergence preflight + recon doc onto reconcile |
| `6692afb3` | union the booking + account-deletion closures into the security repair set |
| `1bf963a8` | privilege separation plan + empirical leak proof |
| `9ba749da` | port the exit-2 (inconclusive vs drift) verifier fix |

## The convergence plan is stale and must not be applied

While making the booking closure a *required* member of any approved set, the
validator was run against the committed `convergence_plan.approved.json` and
**refused it**, naming six omitted repairs:

```
zz…_function_privilege_closure.sql
zz…_payment_entitlement_schema_closure.sql
zz…_create_audit_event_not_null_closure.sql
zz…_public_booking_tenant_isolation.sql            (required as of 6692afb3)
zz…_account_deletion_cron_auth_rpc_closure.sql     (required as of 6692afb3)
20261022090000_account_deletion_scheduler_auth_repair.sql  (required as of 6692afb3)
```

The first three were already missing **before** this session's change, so the
committed plan would never have passed its own validator — the apply set was
stale regardless. Regenerating it needs a live drift report, which needs
owner-approved read access.

## The ordering hazard, proven

Both candidates replayed from scratch on `postgres:15`, then
`GRANT EXECUTE ON FUNCTION public.get_current_staff() TO anon` applied (what
`20260825180000_live_gaps_repair.sql` does at line 38 — verified by reading the
file, not inferred):

| candidate | read as `anon` | result |
| --- | --- | --- |
| release (490) | `count(*) FROM services` | **2** |
| | `count(*) FROM appointments` | **2** |
| | `count(DISTINCT business_id) FROM services` | **2 tenants** |
| merged | `count(*) FROM services` | `ERROR: permission denied for table services` |

So the release candidate leaks two tenants' services and appointment notes to
anon once the grant lands, and the merged candidate does not. The difference is
whether one file is in the set — which is why it is now a required member.

## Still open

- The merged candidate is **local only**. No push (repo policy).
- Commit-level provenance of the live bundle (CL-11/CL-17) is unverified — the
  recorded hash equality does not reproduce. See the closure ledger.
- The three genuine production blockers are unchanged: live DB convergence
  (needs owner-approved DB access), edge-function redeploy
  (`SUPABASE_ACCESS_TOKEN`), and the account-level GitHub Actions runner
  outage.


## Upgrade rehearsal: re-run, and what it actually proves

The rehearsal was **re-run independently on this candidate** rather than trusted
from the PR body. Result: **23 of 23 reviewed migrations apply, 55 of 55
assertions pass, 0 FAIL**. The "8 of 23 fail" headline on #593 described the
state before the ordering fix landed; it no longer reproduces.

The rehearsal is not a formality — it is the only check that builds a
production-faithful baseline (drops the 16 recorded drifted columns, recreates
the permissive pre-closure export policies, drops the 8 recorded missing
objects) and then applies only the reviewed set. A fresh-chain apply cannot
detect an upgrade defect, because a fresh chain never has the drift.

## The apply is hard-blocked, and that is correct

`validate_convergence_plan.py` **refuses the committed approved set** (exit 11):

```
reviewed set omits security-critical repair migration(s):
  zz…_function_privilege_closure.sql
  zz…_payment_entitlement_schema_closure.sql
  zz…_create_audit_event_not_null_closure.sql
  zz…_public_booking_tenant_isolation.sql
  zz…_account_deletion_cron_auth_rpc_closure.sql
  20261022090000_account_deletion_scheduler_auth_repair.sql
```

`apply_convergence_plan.sh` calls the validator first and exits non-zero before
touching the database, so **nothing would be applied**. The plan being stale is
therefore a blocker, not a live hazard — but it does mean the convergence path
cannot run until the plan is regenerated.

Regenerating is itself blocked:

```
$ python3 scripts/plan_migration_convergence.py
REFUSED: drift reports are placeholders, not a live probe:
  - verification_report target=https://example.supabase.co
```

The committed `verification_report.json` carries a placeholder target, so the
generator correctly refuses to plan from it. A real regeneration needs a live
probe with a key that can reach every object.

## The ordering preflight has a blind spot, and it is the same one

`check_convergence_order_dependencies.py` reports 12 columns altered by the set
that the set does not create, under the heading:

> `must pre-exist in the target`

That is an **assumption, not a check**. It is true only if the target already
has the object — and the whole premise of a convergence apply is that it does
not. The rehearsal falsifies it: `teams.code`, `staff.functional_role_id` and
`security_audit_log` are each referenced by a reviewed migration, and each is
created only by a migration *outside* the set (`039_operations_backbone.sql`,
`027_functional_roles.sql`, `999_security_fixes.sql`).

The preflight passes today because the objects happen to exist on the fresh
chain it inspects. On a production-faithful baseline they do not, which is
exactly the shape the rehearsal caught. Converting that INFO line into a checked
assertion requires a machine-readable record of what the target actually
contains; that record does not exist in the repository yet.

---

# Part 2 — Live catalog reconciliation (2026-10-23)

Part 1 above ends by naming the blind spot: the ordering preflight treats
"must pre-exist in the target" as an assumption because no machine-readable
record of what the target contains exists. This part builds that record and
resolves the blind spot — and in doing so replaces the production picture.

## The REST probe undercounts, and the reason is structural

`verify_production_contract.py` decides existence from an HTTP status:

```python
def table_exists(...):
    # 404 -> False,  0 (unreachable) -> None,  anything else -> True
```

With RLS enabled and no client policy — how this repository secures
`security_audit_log` — PostgREST answers **401**. That is not 404, so the probe
returned **True for a table that does not exist**. Measured: `security_audit_log`
and `audit_logs` both answer 401; only `audit_logs` exists. The probe's
`frontend_referenced=False` filter then excluded `security_audit_log` from the
sweep. The absence was invisible twice over.

This is not hypothetical. Production carries `log_security_event` and
`riverways_security_center` as plpgsql functions referencing the missing table.
plpgsql defers relation resolution to call time, so they exist and fail when
called.

## A catalog probe, validated before it is trusted

`scripts/verify_production_contract_db.py` reads `pg_catalog` over the read-only
connection and pins `default_transaction_read_only = on`, so an accidental write
fails with 25006 rather than succeeding.

A probe that reports "everything missing" is as useless as one that reports
"nothing missing", so it was controlled first: against a database carrying the
full 494-migration chain it reports **0 missing / 0 drift**. Two bugs surfaced
only because of that control:

- `pg_get_function_arguments` renders defaults, and a default can contain a
  comma (`p_period_start date DEFAULT ((now())::date), p_period_end date`), so
  naive splitting produced three fragments from two parameters. Fixed with
  depth-aware splitting.
- The hand-maintained manifest still lists `track_event`, which
  `111_analytics_events_reconciliation.sql` drops on purpose. Reporting it as
  MISSING creates an unrepairable item. Static detection of "deliberately
  dropped" was unreliable — the overload closures drop specific signatures inside
  guarded `do $$` blocks — so the probe now takes `--reference-dsn` and compares
  against a database carrying the whole chain.

## The true production state

| | count |
|---|---|
| present | 1079 |
| **missing** | **132** (88 functions, 43 tables, 1 view) |
| signature drift | 5 |
| stale manifest entries | 1 (`track_event`) |

**This is not a privilege artifact.** The connection is `postgres`, the owner, so
`information_schema` is unfiltered; `pg_class` independently confirms these
relations do not exist. Production carries 537 tables against the chain's 543.

## Production is a partial, unrecorded apply

Production records 480 of 494 migrations. These are recorded **zero** times:

```
023  037  038  039  040  045  046  056  060  078  109  111  998  999
```

Yet production **has** `company_home_blocks`, which only `023` creates. The
recorded ledger and the actual schema disagree, so production is neither "chain
applied" nor "chain absent" — it is a partial apply whose ledger does not
describe it.

## The reviewed set does not converge production

Regenerating from the live catalog report produced a **75-migration**
`reviewed_apply_set` (143 items), replacing the 29 derived from the REST report.
Applied to a production replica — `pg_dump --schema-only` loaded into a matching
PostgreSQL 17 container, 533 of 537 tables reproduced — with `ON_ERROR_STOP=1`:

> **28 of 75 migrations abort.**

Each cause was verified directly against production:

| migration | abort | production fact |
|---|---|---|
| `023_company_home_blocks` | `relation "company_home_blocks" already exists` | **exists** |
| `029_beta_testing_infrastructure` | `column "description" of "feature_flags" does not exist` | **absent**; production has `business_id, created_at, enabled_for_beta, enabled_globally, id, key, name, rollout_percentage` |

Re-applying **leniently** — every statement that can run, runs — still leaves
**51 objects missing**, with ten statements failing
`current transaction is aborted`. The set is a plan for the state the REST report
described, not for the state production is in.

## Payment consequence

`settle_verified_paystack_payment` and `settle_verified_paddle_subscription` do
not exist in production (`pg_proc` count 0; no settlement function under any
other name). The reviewed set does create the Paystack one, so this is a
convergence gap rather than a missing artifact — but until it converges, a real
charge would be verified, recorded, and then fail to settle. The real-payment
test would consume a live charge to discover that. The directive requires the
payment be the last test, and this is why.

## What closed the preflight blind spot

`check_convergence_order_dependencies.py` now takes `--target-db` and **checks**
what it previously assumed: a table read by a SQL-language body that the set does
not create must exist in the target. Negative control against production — with
the fix removed from the set — fails and names `security_audit_log`; with the fix
present it passes. Relation detection excludes `EXTRACT(... FROM ...)`, table
aliases, CTEs and function calls, each of which had produced a phantom table.

## Required before a real payment

1. A convergence plan modelling production's **partial, unrecorded** apply.
2. Every migration in it idempotent or guarded, so a re-apply does not abort at
   `023`.
3. Rehearsed to **0 missing / 0 drift** on a production replica, with the control
   proving the rehearsal can fail.
4. `settle_verified_paystack_payment` present in production with correct grants.
5. Then Phases 4 and 5 of the directive.
