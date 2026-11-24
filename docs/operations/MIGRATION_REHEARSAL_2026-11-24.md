# Migration-safety rehearsal — 2026-11-24

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `4c2f8565e3537491b9212b8e4d92f6a255358579` (`main`, `--depth 1` clone)
**Disposable DB:** **none available in this sandbox.** `psql` and `pg_isready` are absent and the
Docker daemon is unreachable (`docker info` exits 1). The run environment contract forbids
installing a database here, so no container was provisioned and no retry was attempted.
**No production contact. `SUPABASE_DB_URL` was never read. No migration and no approved plan was
edited** (working tree clean before and after).

**Verdict: NOT CERTIFIED (BLOCKED).** The chain was not applied to any database this run, so
chain safety, replay idempotency and live privilege behaviour remain **unverified**. Everything
that runs without a database — the scope-match validator, the 21-guard fail-closed suite, eight
independent validator negative controls bracketed by positive controls, and four offline schema
checks — **passes**. Local passes are not a substitute for applying the chain and are not reported
as certification.

**Claim status: `blocked`** (terminal; this run leaves no `in_progress` claim).

> This report was created by an AI agent (OpenHands) on behalf of Avenize.

## Results

| Step | Result | Class |
| --- | --- | --- |
| 1. Provision disposable PostgreSQL 15 | **BLOCKED (no database in sandbox)** | UNRESOLVED |
| 2. Shim + chain via `check_migration_apply.py` | **BLOCKED** (exit 1, `FileNotFoundError: 'psql'`) | UNRESOLVED |
| 3. Idempotency replay | **BLOCKED (no database)** | UNRESOLVED |
| 4. Missing-object baseline | **BLOCKED (live)**; static proxy PASS (74 re-declared tables, 0 shadowed columns) | UNRESOLVED / TEST-CONFIRMED |
| 5. Prerequisites and privileges | **BLOCKED (live)**; source analysis below | UNRESOLVED / SOURCE-CONFIRMED |
| 6. Scope match | PASS — exit 0, 13/13, exact order + sha256 | TEST-CONFIRMED |
| 7. Negative controls | PASS — 21/21 guards, plus 8/8 independent controls | TEST-CONFIRMED |
| `tests/database/*.sql` suites | **BLOCKED** (contract: not run here) | UNRESOLVED |
| Offline shadowed-table / repair coverage / schema drift | PASS (0 shadowed, 330=330, 261 tables) | TEST-CONFIRMED |
| Convergence gates wired into blocking CI | **FAIL (validator not invoked by any workflow step)** | SOURCE-CONFIRMED |

## Findings

1. **The database rehearsal is blocked, not passed.** `command -v psql` and `command -v
   pg_isready` both fail. `/usr/bin/docker` exists but `docker info` exits 1, so no daemon is
   reachable. `python3 scripts/check_migration_apply.py` exits 1 with
   `FileNotFoundError: [Errno 2] No such file or directory: 'psql'` — it never reaches a
   connection. Per the contract, no install was attempted and the check is recorded BLOCKED.

2. **Scope match is exact.** `python3 scripts/validate_convergence_plan.py` exits 0 and prints the
   13 reviewed migrations in order. `convergence_plan.json`'s `reviewed_apply_set` is list-equal
   to `convergence_plan.approved.json`'s, and all 13 files re-hash to the approved SHA-256. This
   proves the reviewed set was not widened after review. It does **not** prove the set is safe to
   apply.

3. **The validator fails closed, and the fixture is not the reason.** On a throwaway `REPO_ROOT`
   holding copies of the 13 reviewed migrations plus plan and approved snapshot (real tree
   untouched), with positive controls run both before and after:

   | Control | Exit | Expected |
   | --- | --- | --- |
   | untouched fixture (positive) | 0 | 0 |
   | reorder `reviewed_apply_set` | 5 | 5 |
   | drop one entry | 5 | 5 |
   | append unapproved entry | 5 | 5 |
   | mutate an on-disk migration's content | 8 | 8 |
   | delete a named migration file | 7 | 7 |
   | mutate an approved sha256 | 8 | 8 |
   | unparseable plan | 2 | 2 |
   | restored fixture (positive) | 0 | 0 |

   The bracketing positive controls matter: a validator that fails everything is as useless as one
   that passes everything, so both directions were demonstrated.

4. **The chain depends on the shim for its roles.** `anon`, `authenticated` and `service_role` are
   created only by `tests/database/ci_shim.sql` (lines 39–45) — no migration creates them, while
   318 migration files reference `authenticated`, 49 `service_role` and 186 `anon`. The shim must be
   applied before `001`.

5. **Extensions are best-effort, so a missing extension is swallowed.** `pgcrypto` (`IF NOT
   EXISTS`), `pg_net`, `pg_cron` and `postgis` are each created inside `DO $$ … EXCEPTION WHEN
   OTHERS …` guards. On a host without one of them the migration still "applies cleanly" while the
   dependent objects (geofence RPCs, cron schedules, outbound HTTP) silently do not exist. Live
   confirmation is BLOCKED.

6. **The missing-object scenario is structurally present.** Reviewed migrations declare
   `comment_attachments` in `20261008103000` and again in `20261008200000`, plus `demand_activity`,
   `lead_requests` and `sales_orders`, with `CREATE TABLE IF NOT EXISTS` — a silent no-op on an
   existing table. The two `comment_attachments` bodies are column-identical and there is no
   `ALTER TABLE … ADD COLUMN` for it anywhere, and the static checker reports 0 shadowed columns
   across 74 re-declared tables, so no column loss is evident statically. A live rehearsal is still
   required to confirm. BLOCKED.

7. **Convergence gates are not blocking CI.** `scripts/validate_convergence_plan.py` and
   `scripts/apply_convergence_plan.sh` appear in `.github/workflows/schema-drift.yml` only as
   `paths:` filters, never as a `run:` step. `scripts/test_convergence_guards.sh` is referenced by
   no workflow. `scripts/check_migration_apply.py` **is** invoked at `.github/workflows/ci.yml:244`
   in the `database-tests` job, but that job needs a hosted runner, and Actions cannot allocate
   runners on this account (`runner_id=0`, zero steps = infrastructure BLOCKED). A drifted reviewed
   set would not block a PR today.

8. **Static indicators still suggest replay is not idempotent — INFERRED only.** 469 migrations;
   1,308 `CREATE POLICY`, 298 `CREATE TRIGGER`, 18 unguarded `CREATE TABLE`, 6 `CREATE TYPE`.
   PostgreSQL 15 has no `CREATE POLICY IF NOT EXISTS`. Not observed this run.

## Blockers (reported, not repaired)

- **D1 (P0, BLOCKED)** — no database in sandbox; fresh apply, idempotency replay, live
  missing-object rehearsal and privilege checks could not run.
- **D2 (P1, SOURCE-CONFIRMED)** — the convergence scope validator and guard suite are not invoked
  by any workflow `run:` step, so they do not block a PR.
- **D3 (P2, INFERRED)** — static DDL counts indicate replay is unlikely to be idempotent; needs a
  database to confirm.

## Prior-run context (not re-verified here)

Earlier Automation C runs on this same candidate reported a non-idempotent replay (~93/469 files),
a mutated grant/policy surface, and two replay-only security regressions. Those are prior-run
observations, not this run's evidence; this run could not confirm or refute them. See #812 / #809 /
#803 and PR #818.

## Reproduce

```
git clone --depth 1 https://x-access-token:<redacted>@github.com/akinsify00511-cpu/fabric.git
cd fabric && git rev-parse HEAD                 # 4c2f8565e3537491b9212b8e4d92f6a255358579
python3 scripts/validate_convergence_plan.py    # exit 0, 13 entries
bash scripts/test_convergence_guards.sh         # guards passed: 21 | failed: 0
bash scripts/test_verifier_negatives.sh         # negative checks passed: 8 | failed: 0
python3 scripts/check_shadowed_table_definitions.py   # OK, 0 shadowed
python3 scripts/check_shadowed_repair_coverage.py     # PASS, 330 == 330
python3 scripts/check_schema_drift.py                 # OK, 261 tables / 26 RPCs / 5 buckets
python3 scripts/check_migration_apply.py              # exit 1, psql absent -> BLOCKED
```

## Evidence boundary

SOURCE-CONFIRMED: chain length, per-migration sha256, missing-object declarations, CI wiring,
static DDL counts, shim role/extension inventory. TEST-CONFIRMED: scope match, guard suite, verifier
negatives, offline schema checks, independent negative controls. BROWSER-CONFIRMED: none.
SECURITY-CONFIRMED: none this run. INFERRED: replay non-idempotency. UNRESOLVED: all live-database
behaviour; GitHub Actions runner allocation (`runner_id=0`).
