# Convergence plan coverage defect — CL-56 (2026-10-23)

Status: **FIXED and verified.** The approved convergence plan omitted six
security-critical repair migrations. Applying it as committed would have left
production with unrepaired cross-tenant exposure and missing objects.

Branch: `reconcile/pre-ads-final-fail-closed` (base `26604fe2`).

## What was wrong

The approved plan (`supabase/contract/convergence_plan.approved.json`) listed
**23** migrations and **15** closure targets, while the live verification report
recorded **20** missing objects. Six objects were absent from the plan:

| Object | Kind | Consequence if omitted |
|---|---|---|
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | security | privilege repair never applied |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql` | security | entitlement repair never applied |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_create_audit_event_not_null_closure.sql` | security | audit-event repair never applied |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_public_booking_tenant_isolation.sql` | security | **cross-tenant read leak on the public booking surface stays open** |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql` | security | scheduler auth repair never applied |
| `20261022090000_account_deletion_scheduler_auth_repair.sql` | security | account-deletion scheduler auth never repaired |

The plan's own validator **rejected the committed plan**:

```
$ python3 scripts/validate_convergence_plan.py
ERROR: reviewed set omits security-critical repair migration(s): [...6 files...].
The plan is stale — it was generated before those repairs existed.
exit 11
```

The plan derives `closure_targets` from the verification report at generation
time. Because it was generated from an earlier report (15 missing), later
security closures never entered the reviewed set. The plan is only as complete
as the report it was generated from.

## Fix

1. Regenerated the plan from the fresh live report:
   `python3 scripts/plan_migration_convergence.py` → 29 migrations, 19 targets
   (was 23/15). Six migrations added, none removed.
2. Re-approved so the sha256 pins match: `python3 scripts/approve_convergence_plan.py`.
3. `python3 scripts/validate_convergence_plan.py` → **exit 0**.
4. `scripts/apply_convergence_plan.sh --dry-run` → **DRY RUN — validated, nothing applied.**

## Three rehearsal defects fixed (found by challenging the rehearsal)

The rehearsal initially reported PASS for the wrong reasons. Each defect was
reproduced before it was fixed.

1. **Rehearsed the wrong plan file.** `rehearse_convergence_from_live.sh` read
   `convergence_plan.json` (unreviewed) while production applies
   `convergence_plan.approved.json` (sha256-pinned). The rehearsal could pass on
   a set production would never run. Measured: removing a closure from the
   unreviewed file still PASSED; the same removal from the approved file
   correctly FAILED.
2. **Zero-argument functions asserted as absent.** The overload comparison used
   `array_agg(...) = array_agg(...)`; for a zero-arg function both sides are
   NULL, and `NULL = NULL` is NULL, so `count(*)` was 0 and a correct apply was
   reported as a failure (`staff_visible_birthdays`). Fixed by coalescing both
   aggregates to an empty array.
3. **Buckets asserted as functions.** The missing-kind branch handled `table`
   but not `bucket`, so the `files` bucket was probed in `pg_proc` and reported
   absent even when present. Fixed to assert `storage.buckets`, and the drop
   phase now deletes the bucket row instead of emitting `DROP FUNCTION`.

## Guards repaired (they depended on the bug)

`scripts/test_convergence_guards.sh` used the committed plan as its "stale plan"
fixture. Once the plan was corrected, two guards silently degraded into no-ops
(`guards passed: 30 | failed: 2`). Both fixtures now construct staleness
explicitly by removing a known repair from a known-good plan, so the rule stays
under test regardless of the state of the committed artifacts.

## Verification (all executed)

| Check | Result |
|---|---|
| `validate_convergence_plan.py` | exit **0** (was 11) |
| `apply_convergence_plan.sh --dry-run` | **validated, nothing applied** |
| `test_convergence_guards.sh` | **32 passed / 0 failed** |
| `test_fail_closed_verification.py` | **21 passed / 0 failed** |
| `rehearse_convergence_from_live.sh` | **REHEARSAL PASS** — 71 assertions |
| Rehearsal negative control (remove one closure from the approved plan) | **exit 1**, names the two unrecovered booking functions |
| Full migration chain on a fresh production-shaped clone | **493/493 applied, 0 failures** |
| `check_schema_drift.py` | 257 tables / 26 RPCs / 5 buckets backed |
| `check_export_permission_parity.py` | PASS — 45 role/entity cases |
| `npm run typecheck` | exit 0 |
| `npm run test:unit` | **1659/1659 passed** (189 files) |
| `npm run build` | exit 0 |
| `check_edge_functions.sh` (deno 2.9.8) | PASS — 21 tests |

Environment for the rehearsal: fresh `postgres:17` container, `tests/database/ci_shim.sql`
then the full chain, then `rehearse_convergence_from_live.sh`.

## Still blocked (owner action, unchanged)

Applying the corrected plan to production requires `SUPABASE_DB_URL`, which is
not available in this environment. Production remains frozen and untouched.

## Publication status

The fix is committed on the local branch `reconcile/pre-ads-final-fail-closed`.
Pushing is **blocked**: `GITHUB_TOKEN` returns `401 Bad credentials` on
`api.github.com/user`, and `git fetch` hangs on an interactive credential
prompt. This is the recurring token-expiry condition recorded in prior sessions
(refreshing the remote URL does not help — the token itself is dead). The commit
is intact locally; no production writes were made.
