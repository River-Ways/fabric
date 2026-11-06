# Migration-safety rehearsal — 2026-11-06 (Automation C)

**Repository:** `akinsify00511-cpu/fabric`
**Candidate SHA:** `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (`main`)
**Database:** disposable PostgreSQL `15.19 (Debian 15.19-1.pgdg13+2)`, scratch dbs `avenize_rehearsal` / `avenize_fresh` / `avenize_fixture`
**Production contact:** none. No production credential read. Disposable databases destroyed after the run.
**Verdict:** **NOT CERTIFIED**

## Summary

| Step | Result | Evidence class |
| --- | --- | --- |
| Shim apply (`tests/database/ci_shim.sql`) | PASS (exit 0) | TEST-CONFIRMED |
| Fresh apply of full chain (466/466) | PASS (exit 0, 28s) | TEST-CONFIRMED |
| Idempotency replay | **FAIL** — 374/466 clean, 92 failures | TEST-CONFIRMED |
| Missing-object baseline probe | CONFIRMED silent no-op | TEST-CONFIRMED |
| Prerequisites (extensions/roles/functions) | PASS | TEST-CONFIRMED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0) | TEST-CONFIRMED |
| Convergence guards (21) / verifier negatives (8) | PASS (0 failed) | TEST-CONFIRMED |
| Validator negative controls (5 mutations) | PASS — fails closed on every mutation | TEST-CONFIRMED |
| RLS surface after replay | **DESTRUCTIVELY MUTATED** | TEST-CONFIRMED |
| `anon` read of `public.user_xp` after replay | **EXPOSED** (fresh=0, replay=1) | TEST-CONFIRMED |

The migration chain applies cleanly once. It is **not idempotent**: a second
application fails 92 of 466 migrations and leaves the RLS surface in a weaker
state than the first application. This is a release blocker, not a warning.

The result reproduces the 2026-11-04 rehearsal (PR #653) on the same candidate
SHA: same 92/466 replay failure count, same `anon` exposure, same dropped
policies. Nothing has changed on `main` since.

## Commands and exit codes

```
# shim
psql -v ON_ERROR_STOP=1 -q -f tests/database/ci_shim.sql            # exit 0
# fresh apply
python3 scripts/check_migration_apply.py                            # exit 0, applied 466/466, 28s
# replay (second application, same database)
psql -v ON_ERROR_STOP=1 -q -f <each migration, sorted>              # 374/466 clean, 92 failures, 22s
# scope match
python3 scripts/validate_convergence_plan.py                        # exit 0
# guards / verifier negatives
bash scripts/test_convergence_guards.sh                             # 21 passed / 0 failed
bash scripts/test_verifier_negatives.sh                             # 8 passed / 0 failed
# validator negative controls
PLAN_FILE=…/plan_drop.json    … validate_convergence_plan.py        # exit 5 (dropped entry)
PLAN_FILE=…/plan_reorder.json … validate_convergence_plan.py        # exit 5 (reordered set)
APPROVED_FILE=…/approved_badhash.json …                             # exit 8 (mutated hash)
PLAN_FILE=…/nope.json …                                             # exit 2 (missing plan)
APPROVED_FILE=…/nope.json …                                         # exit 6 (missing approved)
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
010_accounting.sql:13: ERROR:  type "account_type" already exists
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

Live probe inside the disposable databases (identical on both):

```
insert into auth.users (id, email) values ('…aa','probe@example.test');
insert into public.user_xp (user_id, xp_total, level, streak_days) values ('…aa',100,1,1);
set role anon;
select count(*) from public.user_xp;   -> fresh=0, replay=1
```

An unauthenticated (`anon`) role reads another user's XP row on the replayed
database and cannot on the fresh one. Corresponds to open issue **#645**.

## Blocker B3 — replay drops hardened tenant policies (P0, SOURCE-CONFIRMED)

Net RLS surface after replay (fresh → replay): policies 1097 → 1091,
functions 775 → 776, triggers 377 → 379. The drop is not benign:

- `public.business_entitlements` — 4 policies removed
  (`Admins can manage business entitlements`, `Business members can update entitlements`,
  `Business members can view entitlements`, `Staff can read own business entitlements`).
- `public.requisitions` — 3 business-membership policies removed.
- `public.meetings` — policies silently weakened `{public}` → `{authenticated}` and
  re-pointed from `staff`-based checks to `get_current_staff()`.
- `public.channel_members`, `public.strategic_objectives`, `public.action_reversals`,
  `public.user_xp` — additional policy churn between fresh and replay snapshots
  (10 replay-only policy lines, 12 fresh-only policy lines).

Corresponds to open issues **#636** and **#640**.

## Blocker B4 — issue #614 provenance not independently reproducible (P0, UNRESOLVED)

Issue **#614** (P0 ads gate: convergence-plan provenance independently
reproducible) remains open. The approved snapshot
(`supabase/contract/convergence_plan.approved.json`) records
`generated_from.verification_report = supabase/contract/verification_report.json`,
but that file is **gitignored** (`.gitignore:32`) and is absent from the tree.
The approved reviewed set therefore cannot be regenerated from committed source
in this run. The snapshot is self-consistent and the scope match passes against
it, but its provenance is not independently reproducible. Recorded as
UNRESOLVED, not PASS.

## Missing-object baseline (TEST-CONFIRMED)

`CREATE TABLE IF NOT EXISTS` on an already-existing table is a silent no-op and
does not add missing columns. Isolated fixture `avenize_fixture`: a drifted
`activity_timeline` exists with columns `id,title`; re-declaring it with the full
definition including `entity_type` emits `NOTICE: relation "activity_timeline"
already exists, skipping` and the column set stays `id,title`
(`entity_type_present_after=0`). The documented missing-object hazard is
confirmed.

## Prerequisites and privileges (PASS)

- Extensions present before dependent objects: `pgcrypto 1.3`, `ltree 1.2`, `plpgsql 1.0`.
- Roles present: `anon`, `authenticated`, `service_role` (plus `postgres`).
- Prerequisite functions resolve: `gen_random_uuid()` and `auth.uid()`.

## Scope match (PASS)

`python3 scripts/validate_convergence_plan.py` exits 0 against the approved
snapshot: the proposed 13-migration set matches
`supabase/contract/convergence_plan.approved.json` exactly (order and
per-migration SHA-256). No drift.

## Negative controls (PASS)

`scripts/test_convergence_guards.sh`: 21 passed / 0 failed.
`scripts/test_verifier_negatives.sh`: 8 passed / 0 failed.

The convergence-plan validator was exercised against five deliberate mutations
and fails closed on every one — it is a real control, not a pass-everything
check:

| Control | Mutation | Exit |
| --- | --- | --- |
| NC0 | none (baseline) | 0 |
| NC1 | drop one entry from the reviewed set | 5 |
| NC2 | reorder the reviewed set | 5 |
| NC3 | mutate a SHA-256 in the approved snapshot | 8 |
| NC4 | plan file missing | 2 |
| NC5 | approved snapshot missing | 6 |

## Not verified / gaps

- `tests/database/*.sql` suites were not run as a standalone suite in this
  sandbox path; the rehearsal exercised the migration chain itself. Recorded as
  a verification gap, not a pass.
- Issue #614 provenance reproducibility — UNRESOLVED (see B4).
- GitHub Actions cannot allocate runners (`runner_id=0`, zero steps =
  infrastructure BLOCKED). No CI execution is claimed. Do not treat any workflow
  as having run for this candidate.

## Evidence standard

| Class | Items |
| --- | --- |
| SOURCE-CONFIRMED | policy/function/trigger deltas from `pg_policies` and catalog snapshots; approved-plan contents |
| TEST-CONFIRMED | shim apply, fresh apply, replay failures, anon probe, missing-object no-op, prerequisites, scope match, negative controls |
| BROWSER-CONFIRMED | none |
| SECURITY-CONFIRMED | none (no security-team sign-off in this run) |
| INFERRED | CI runner unavailability |
| UNRESOLVED | issue #614 provenance reproducibility; `tests/database/*.sql` suite results |

## Verdict

**NOT CERTIFIED.** The chain is non-idempotent and its replay weakens the RLS
surface, including a reproducible `anon` read of `public.user_xp`. Release gates
must remain closed on these grounds until #614, #636, #640, and #645 are resolved
and re-rehearsed.
