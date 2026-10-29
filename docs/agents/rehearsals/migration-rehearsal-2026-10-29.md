# Migration-safety rehearsal — 2026-10-29 (Automation C)

Candidate SHA: `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0`
Environment: disposable PostgreSQL **15.19** (`postgres:15`), scratch DB, no production contact.
Sandbox has no local Postgres; rehearsal used a disposable container. No production credential read.

## Evidence classes
- SOURCE-CONFIRMED: repository files, workflows, plan JSON.
- TEST-CONFIRMED: executed in the disposable DB / no-DB guards.
- INFERRED: reasoning from source.
- UNRESOLVED / BLOCKED: not executed here.

## Results

| Step | Check | Result | Class |
| --- | --- | --- | --- |
| 2 | Full chain apply on empty baseline via `check_migration_apply.py` | **PASS** — 466/466 applied cleanly (~66s) | TEST-CONFIRMED |
| 3 | Idempotency replay of full chain | **FAIL** — 374 ok / 92 fail | TEST-CONFIRMED |
| 4 | Missing-object baseline (`CREATE TABLE IF NOT EXISTS` re-declare) | **CONFIRMED DEFECT** — silent no-op; added column not created | TEST-CONFIRMED |
| 5 | Prerequisites / privileges inventory | **PASS** — captured | TEST-CONFIRMED |
| 6 | Scope match `validate_convergence_plan.py` | **PASS** (exit 0) — 13 approved == 13 proposed, order+sha | TEST-CONFIRMED |
| 7 | Independent negative controls (5 cases) | **PASS** — all 5 correct | TEST-CONFIRMED |
| — | `scripts/test_convergence_guards.sh` (no-DB) | **PASS** — 21 ok / 0 failed | TEST-CONFIRMED |

### Step 3 — replay is NOT idempotent (FAIL)
Re-applying the chain on an already-migrated DB fails 92 migrations. Histogram:
- 3× `cannot change return type of existing function`
- many `type/trigger/policy ... already exists` (e.g. `notification_category`,
  `event_category`, `account_type`; triggers `strategic_objectives_updated_at`,
  `key_results_updated_at`, `evt_payment_received_insert`, `business_risks_before_insert`;
  policies `handoffs_insert`, `channels_select`).

**Notable:** `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260` raises
`tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts
p_business_id without a membership guard` on replay (line 230). A replay converts a
security-closure assertion into a hard failure — a re-run is not merely noisy, it is unsafe.

Failures are **not** confined to the 9-migration `bounded_replay_set` in
`convergence_plan.json` (0 of 92 failures are in that set, 0 in `closure_migration_set`).

### Step 4 — missing-object baseline (TEST-CONFIRMED)
```sql
CREATE TABLE public.nc_probe (id uuid primary key, a text);
CREATE TABLE IF NOT EXISTS public.nc_probe (id uuid primary key, a text, b text);
-- columns_after_redeclare = a,id   <-- column b silently absent
```
The re-declaration is a silent no-op; the documented missing-object scenario reproduces.

### Step 5 — prerequisites / privileges (TEST-CONFIRMED)
- extensions: `ltree`, `pgcrypto`, `plpgsql`
- roles: `anon` (super=f), `authenticated` (super=f), `service_role` (super=f)
- publication: `supabase_realtime`
- schemas: `auth`, `public`, `storage`, `supabase_migrations`
- **RLS: 543/543 public base tables have RLS enabled**

### Step 6 — scope match (TEST-CONFIRMED)
`python3 scripts/validate_convergence_plan.py` → exit 0. Reviewed set (13) matches
`convergence_plan.approved.json` exactly (order + per-migration sha256).

### Step 7 — independent negative controls (TEST-CONFIRMED)
Run outside the repo's own guard harness, on throwaway copies:

| # | Mutation | Exit | Expected |
| - | -------- | ---- | -------- |
| NC1 | mutate a migration sha256 in approved snapshot | 8 | 8 ✅ |
| NC2 | drop an entry from approved snapshot | 5 | 5 ✅ |
| NC3 | reorder approved set | 5 | 5 ✅ |
| NC4 | add unapproved entry to plan | 5 | 5 ✅ |
| NC5 | unmutated control | 0 | 0 ✅ |

The validator is a real control: it fails on mutation, deletion, reorder and addition.

## CI wiring gaps (SOURCE-CONFIRMED)
1. **`scripts/test_convergence_guards.sh` is not wired into any workflow** — no reference
   in `.github/workflows/**`. Its 21 guards never run in CI.
2. **`validate_convergence_plan.py` is never executed** in CI. `schema-drift.yml` lists it
   only under `paths:` triggers (lines 35, 66) and never `run:`s it. Drift in the reviewed
   set is therefore not blocking.
3. **`migration-test` (schema-drift.yml) applies migrations once only** and asserts the
   schema is queryable. It has **no idempotency replay step**, so the 92-migration replay
   failure in Step 3 is invisible to CI.
4. **No missing-object / shadowed-column re-declaration check** is exercised against a live
   DB (the Step 4 defect class).

## Blockers / unverified
- No production DB contact; no production migration applied (per charter and issue #614).
- GitHub Actions cannot allocate runners on this account (runner_id=0, zero steps =
  infrastructure BLOCKED). Workflow execution is **not** claimed here.

## Recommendation
Wire `test_convergence_guards.sh` and `validate_convergence_plan.py` into blocking CI, and
add a replay step to `migration-test`. Do not treat a single-pass apply as idempotency proof.
