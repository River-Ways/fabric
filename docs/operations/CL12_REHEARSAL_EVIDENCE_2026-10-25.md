# CL-12 Convergence — Isolated Rehearsal Evidence

**Date:** 2026-10-25
**Type:** isolated rehearsal (no production access, **0 production writes**)
**Verdict:** **REHEARSAL PASS** — the reviewed 32-migration set converges the
current live drift, on a database that first reproduces that drift.

This is the closest evidence obtainable without `SUPABASE_DB_URL`. It is
**Implemented + Passed in an isolated environment**, not **Deployed**.

---

## Why this is stronger than "the plan validates"

The directive's Priority 1 and 2 require a recovery rehearsal that *can fail*.
A rehearsal that cannot reproduce the fault proves nothing. This one reproduces
today's live drift first, asserts the drift exists, then applies the reviewed
set, then asserts full recovery.

It also models the failure mode that **only** appears on an upgrade and never on
a fresh database: live carries stale overloads and renamed parameters that make
a bare `CREATE OR REPLACE FUNCTION` abort.

## Environment

- `postgres:15` container `avenize-rehearse`, database `avenize`, isolated port
  `55433` — separate from any production or CI database.
- `tests/database/ci_shim.sql` applied (Supabase-compatible surface).
- Full migration chain: **496/496 applied cleanly** (`check_migration_apply.py`).
- Drift source: `supabase/contract/verification_report.json` — my own live probe
  taken **2026-10-25 15:35Z** (`ok 529 / missing 18 / drift 1`), plus
  `column_drift_report.json`. The rehearsal moves with the reports rather than a
  hand-maintained list, so it cannot certify a stale drift shape.

## What the rehearsal did

| Step | Action | Result |
| --- | --- | --- |
| 1 | Recreate live drift: drop the 18 missing objects, drop every overload of the drifted name, drop the drifted columns, and recreate the live upgrade hazards (stale zero-arg `demand_funnel`; `record_financial_audit(p_action)` parameter name) | done |
| 2 | **Assert the drift exists** (negative control) | `stale zero-arg demand_funnel present`; `record_financial_audit uses p_action`; `save_meeting_decision 4-arg absent` — all confirmed |
| 3 | Apply **only** the reviewed apply set | **32/32 applied, none aborted** |
| 4 | Assert every recorded drift item recovered | **19/19 objects + 11/11 columns** |
| 5 | Assert the upgrade hazards are *resolved*, not merely survived | `record_financial_audit now p_event_type`; `no p_action`; `save_meeting_decision 4-arg present` |

```text
REHEARSAL PASS: current live drift recreated, reviewed set applied without
abort, drift fully recovered.
```

## Coverage of the live drift (verified, not asserted)

Independent check of apply-set coverage against the live report:

| Item | Covered |
| --- | --- |
| Missing objects | **18 / 18** |
| Signature drift (`save_meeting_decision`) | **1 / 1** — via `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql`, which drops the stale 3-arg overload and **raises** if ambiguity remains |
| Column drift | **6 tables / 11 columns** |

Apply-set files present in the tree: **32 / 32**.

## Full database suite on the converged database

`bash scripts/run_db_suites.sh --exclude-legacy` against the rehearsed database:

```text
suites: 62 passed | 0 failed | 4 skipped
```

The 4 skipped are honest, not suppressed:

- `01_rls_policies`, `02_financial_functions`, `03_integration_tests` — **retired**
  legacy suites with a stated reason.
- `44_ads_payment_reference_proof` — **instrumented**, marked *"needs production
  evidence — not a pass"*. It is not reported as passing.

### The Priority 3 controls, individually confirmed

| Suite | Covers | Result |
| --- | --- | --- |
| `07_paystack_atomic_settlement` | atomic settlement, failure rollback, conflicting-accounting replay | **PASS** |
| `42_paddle_atomic_settlement` | Paddle atomic settlement | **PASS** |
| `30_export_authorization` | 8 groups incl. only-owner/admin authorized, inactive owner fails closed, **cross-business owner isolation**, resolver not reachable by authenticated users, storage artifacts require current authority | **PASS** |
| `32_tenant_rpc_authorization` | tenant RPC authorization | **PASS** |
| `46_subscription_entitlement_activation` | entitlement activation | **PASS** |
| `47_verified_payment_entitlement_journey` | verified payment → entitlement journey | **PASS** |
| `43_copilot_read_confidentiality` | copilot conversation privacy | **PASS** |
| `39_notification_read_confidentiality` | notification confidentiality | **PASS** |
| `49_public_booking_tenant_isolation` | public booking tenant isolation | **PASS** |
| `50_account_deletion_cron_authorization` | cron authorization | **PASS** |
| `45_privileged_function_exposure_closure` | privileged function exposure | **PASS** |
| `48_function_privilege_closure` | function privilege closure | **PASS** |

## What this does NOT establish

- **It is not production.** Nothing was applied to the live database; the
  container is isolated and the runs are local.
- It does not substitute for the live `verify-production.sh` result, which
  still reports 2 failures until the set is applied to production.
- It does not prove the deployed commit. The served bundle
  (`assets/index-CEYPXjZy.js`) carries no commit SHA and production deploys are
  `workflow_dispatch`-only, so the deployed commit cannot be identified from
  here.

## What it does establish

The remaining CL-12 work is an **authorized apply**, not an investigation. The
set is complete for the recorded drift, applies without aborting against live's
stale overloads, resolves rather than survives the upgrade hazards, and leaves a
database on which all 62 current DB suites pass.
