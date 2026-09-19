# Migration Chain Remediation — 315/315 Applied, 0 Failures

Date: 2026-09-19
Branch: `fix/ci-remediation-and-real-gate-failures`
PR: #125

## Result

| | Before | After |
|---|---|---|
| Migrations applied (fresh postgres:15) | 306 | **315** |
| Migrations failed | 9 | **0** |

Verified by applying the full chain in filename order on a fresh `postgres:15`
container seeded with `tests/database/ci_shim.sql`. Every file now applies with
`ON_ERROR_STOP=1`, and all touched files re-apply cleanly (idempotent).

## Root causes and fixes

Three distinct defect classes, none of them cosmetic.

### Class A — forward dependency on later-created objects

`20260912223927_security_launch_hardening_v3.sql` sorts before the files that
create the objects it locks down (`999_security_fixes.sql` creates
`auth_rate_limits`; `zzz_auth_protocol_repair.sql` creates the rate-limit
functions). On a fresh chain the lockdown statements aborted.

Fix: guard each statement with the repo's established `to_regclass` /
`to_regprocedure` pattern, so the lockdown applies when the object exists and
is skipped otherwise. This is the same pattern already used elsewhere in the
chain for pg_cron/pg_net/PG17-only syntax.

### Class B — references to functions that are never defined

`verify_business_os_journeys`, `verify_business_os_downstream_effects`,
`verify_business_os_transaction_chains` and `record_financial_audit` are
referenced by privilege statements but **defined nowhere in the repo**. These
are not typos to invent definitions for — fixing them means guarding the
privilege statements, not fabricating the functions.

Fix: `REVOKE`/`GRANT` loops now check `to_regprocedure(...) IS NOT NULL` before
executing, so the lockdown applies if the function is ever introduced and the
chain does not fail today.

Note on `'name(uuid)'::regprocedure`: a **missing** function makes the cast
raise `function does not exist`, and an **array** cast raises the same for the
whole array. Only `to_regprocedure` is NULL-safe. Verified empirically:

```sql
-- raises:
SELECT oid FROM pg_proc WHERE oid = ANY(ARRAY['public.real(uuid)','public.missing(uuid)']::regprocedure[]);
-- returns rows for the ones that exist:
SELECT oid FROM pg_proc WHERE oid IN (SELECT to_regprocedure(v) FROM unnest(ARRAY[...]) AS v);
```

### Class C — `staff.is_active` does not exist (runtime landmines)

The `staff` table has `active BOOLEAN` (migration 002), not `is_active`. Nine
files used `COALESCE(s.is_active, s.active, true)` inside **plpgsql**
functions. plpgsql defers column resolution to execution, so these applied
cleanly and then **threw at call time** — `column s.is_active does not exist`.

These were not caught by applying migrations, only by calling the functions.
They sit in authorization paths (`approve_expense_claim`, member-kind
escalation, staff lifecycle, task/requisition assignment), so they would have
failed closed and broken those features in production.

Fix: `(s.active IS NOT FALSE)`. This is the canonical predicate already used in
fixed files, and it preserves all three intended semantics:

| staff.active | behaviour | intent |
|---|---|---|
| `true` | allowed | active member |
| `false` | denied | deactivated member excluded |
| `null` | allowed | legacy rows default to active |

Verified against a seeded fixture: all three cases pass.

Files: `20260903130824`, `20260914170149`, `20260914170621`, `20260914170702`,
`20260914172122`, `20260914172144`, `20260914174507`, `20260914174542`,
`20260916181000` (29 call sites).

### Latent defect found and documented (not introduced here)

`998_create_all_missing_tables.sql` aborts at line 588 on re-apply
(`cannot change return type of existing function` for
`get_events_in_range(uuid,timestamptz,timestamptz)`), so everything after it —
including the `business_entitlements` and `requisitions` policies and the
blanket grants — silently never applies on a second run. This is pre-existing
debt in a file this change does not otherwise touch. On a fresh chain the file
completes and those policies are created, which is why the fixed chain shows
the stricter authenticated-scoped policy set from launch_v3 rather than the
legacy `roles=public` ones.

## Security posture — unchanged or improved

- `check_auth_rate_limit` / `record_auth_failure` still execute for `anon`;
  `reset_auth_rate_limit` for `authenticated`. The flags are what makes the
  pre-auth login rate-limit protocol work, so guarding the *redundant* grants
  in launch_v3 loses no posture — `zzz_auth_protocol_repair.sql` grants them
  after it creates the functions.
- `auth_rate_limits` and `security_audit_log` both have RLS enabled.
- `anon` is denied direct reads of `business_entitlements` in both the old and
  new states (verified with `SET ROLE anon`).
- The fixed chain has **more** policy-covered tables (463 vs 461) and fails
  **5 fewer** files, with **zero new** failures.

## Verification

| Gate | Result |
|---|---|
| Migration chain (fresh postgres:15) | 315 applied / 0 failed |
| Idempotency (re-apply touched files) | 11/11 pass |
| `staff.active` semantics (3 cases) | pass |
| RLS attack suite | exit 0 |
| Governance suite | RELEASE APPROVED |
| Typecheck (`tsc -b --force`) | exit 0 |
| Unit tests | 843/843 (80 files) |
| Edge functions | 26/26 clean |
| Build | exit 0 |
| Design constitution | PASS (964 hex vs 1214 baseline) |
| Contract manifest | deterministic (unchanged) |

## The GitHub Actions failure is a separate, account-level problem

Every workflow on every branch still dies in ~3 seconds with no runner
assigned. This is **not** caused by anything in this change:

```json
{"steps": [], "runner_id": 0, "runner_name": "",
 "runner_group_name": "", "labels": ["ubuntu-latest"],
 "started_at": "...25Z", "completed_at": "...28Z"}
```

Evidence it is account-level rather than workflow-level:

- The same instant failure hits unrelated scheduled workflows
  (`Platform Ops Cron`, `Avenize Control Plane`) that share no code path with
  this branch.
- A manual `workflow_dispatch` and a fresh branch push produce the identical
  signature.
- **Zero successes in the last 300 runs** across the whole repository.

A job that never acquires a runner cannot be fixed by editing workflow YAML.
The remediation is on the account: check GitHub Actions billing/spending limit,
payment method, and whether Actions is enabled for the repository.

## Files changed

This commit (relative to the previous commit on the branch): 17 migration
files plus this document.

Across the whole PR relative to `main`: 39 files, +886/−120 (23 migration
files — the extra files come from the earlier commit that repaired crashing
gates and duplicate migration versions).

`deno.lock` churn appeared during work and was restored; it is not part of
this change.

Derived manifests were regenerated and came back **unchanged** — the guards
alter privilege statements, not the object contract.