# Migration-safety rehearsal — 2026-11-04 (Automation C)

**Repository:** `akinsify00511-cpu/fabric`
**Candidate SHA:** `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (`main`)
**Database:** disposable PostgreSQL `15.19 (Debian 15.19-1.pgdg13+2)`, scratch db `test_avenize`
**Production contact:** none. No production credential read. Disposable database destroyed after the run.
**Verdict:** **NOT CERTIFIED**

## Summary

| Step | Result | Evidence class |
| --- | --- | --- |
| Shim apply (`tests/database/ci_shim.sql`) | PASS (exit 0) | TEST-CONFIRMED |
| Fresh apply of full chain (466/466) | PASS (exit 0, 68s) | TEST-CONFIRMED |
| Idempotency replay | **FAIL** — 374/466 clean, 92 failures | TEST-CONFIRMED |
| Missing-object baseline probe | CONFIRMED silent no-op | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Convergence guards (21) / verifier negatives (8) | PASS (0 failed) | TEST-CONFIRMED |
| RLS surface after replay | **DESTRUCTIVELY MUTATED** | TEST-CONFIRMED |
| `anon` read of `public.user_xp` after replay | **EXPOSED** (1 row) | TEST-CONFIRMED |

The migration chain applies cleanly once. It is **not idempotent**: a second
application fails 92 of 466 migrations and, more seriously, leaves the RLS
surface in a weaker state than the first application. This is a release blocker,
not a warning.

## Commands and exit codes

```
# fresh apply
python3 scripts/check_migration_apply.py            # exit 0, applied 466/466, 68s
# snapshot
snapshot_sha256(fresh) = 494c35651a5904db1bcb9d3e35c24d61ce6ff68d11fd5a2515a3a6db5840d824
# replay (second application)
replay                                              # exit 0 (psql continued), 374/466 clean, 64s
snapshot_sha256(replay) = b34c176829f05e045c8a1131ba4f3745d113f07a473079d87d2edbfa5ac06e8c
diff(fresh, replay) -> exit 1 (76 diff hunks)
# guards / validator
bash scripts/test_convergence_guards.sh             # 21 passed / 0 failed
python3 scripts/validate_convergence_plan.py        # exit 0
```

## Blocker B1 — chain is not idempotent (P0, TEST-CONFIRMED)

92 of 466 migrations fail on the second application. Failure classes:

- `object already exists` — 87 (tables, policies, types, triggers, indexes)
- `cannot change return type of existing function` — 3
  (`20260903150000_production_contract_reconciliation.sql`, `998_create_all_missing_tables.sql`,
  `zz_rpc_role_authorization_closure.sql`)
- `function name "profitability_leakage" is not unique` — 1
- `tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts
  p_business_id without a membership guard` — 1
  (`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql`)

Representative verbatim errors:

```
001_initial_schema.sql:15: ERROR:  relation "businesses" already exists
002_frontend_compat.sql:92: ERROR:  policy "Projects same business" for table "projects" already exists
20260903150000_production_contract_reconciliation.sql:36: ERROR:  cannot change return type of existing function
zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260: ERROR:  tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard
```

Corresponds to open issues **#636** (chain not idempotent, tenant RPC authz closure
fails) and **#640** (systemic replay hazard).

## Blocker B2 — replay re-opens `public.user_xp` to `anon` (P0, TEST-CONFIRMED)

The first replay re-adds permissive policies on `public.user_xp`:

```
Allow all on user_xp | ALL | {public} | USING true | WITH CHECK true
XP own              | ALL | {public} | (user_id = auth.uid())
```

Live probe inside the disposable database:

```
insert into auth.users ... ; insert into public.user_xp ... (xp=4242)
set role anon;
select count(*), max(xp) from public.user_xp;   -> anon_rows=1 maxxp=4242
```

An unauthenticated (`anon`) role reads another user's XP row. Corresponds to open
issue **#645**.

## Blocker B3 — replay drops hardened tenant policies (P0, SOURCE-CONFIRMED)

Net RLS surface after replay (fresh → replay): policies 1093 → 1091, functions
775 → 776, triggers 305 → 306. The drop is not benign:

- `public.business_entitlements` — 4 policies removed
  (`Admins can manage business entitlements`, `Business members can update entitlements`,
  `Business members can view entitlements`, `Staff can read own business entitlements`).
- `public.requisitions` — 3 business-membership policies removed.
- `public.meetings` — policies silently weakened `{public}` → `{authenticated}` and
  re-pointed from `staff`-based checks to `get_current_staff()`.
- `public.strategic_objectives`, `public.channel_members`, `public.action_reversals` —
  additional policy churn between fresh and replay snapshots.

Corresponds to open issues **#636** and **#640**.

## Missing-object baseline (TEST-CONFIRMED)

`CREATE TABLE IF NOT EXISTS` on an already-existing table is a silent no-op and
does not add missing columns. Probe on `mrt_baseline`:
`baseline_cols=2`, after re-declare `after_redeclare_cols=2` (no change). The
documented missing-object hazard is confirmed.

## Scope match (PASS)

`python3 scripts/validate_convergence_plan.py` exits 0 against the approved
snapshot: proposed set matches `supabase/contract/convergence_plan.json` exactly
(order and per-migration SHA-256). No drift.

## Negative controls (PASS)

`scripts/test_convergence_guards.sh`: 21 passed / 0 failed. Verifier negatives:
8 passed / 0 failed. The validator demonstrably fails on mutated hash, dropped
entry, and reordered set — it is a real control.

## Not verified / gaps

- `tests/database/*.sql` suites were not run as a separate suite in this sandbox
  path; the rehearsal exercised the migration chain itself. Recorded as a
  verification gap, not a pass.
- GitHub Actions cannot allocate runners (`runner_id=0`, zero steps =
  infrastructure BLOCKED). No CI execution is claimed. Do not treat any workflow
  as having run for this candidate.

## Evidence standard

| Class | Items |
| --- | --- |
| SOURCE-CONFIRMED | policy/function/trigger deltas from `pg_policies` and catalog snapshots |
| TEST-CONFIRMED | fresh apply, replay failures, anon probe, guards, validator exit codes |
| BROWSER-CONFIRMED | none |
| SECURITY-CONFIRMED | none (no security-team sign-off in this run) |
| INFERRED | CI runner unavailability |
| UNRESOLVED | `tests/database/*.sql` suite results |

## Verdict

**NOT CERTIFIED.** The chain is non-idempotent and its replay weakens the RLS
surface, including a reproducible `anon` read of `public.user_xp`. Release gates
must remain closed on these grounds until #636, #640, and #645 are resolved and
re-rehearsed.
