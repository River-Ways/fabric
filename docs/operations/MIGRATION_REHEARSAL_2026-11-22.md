# Migration-safety rehearsal — 2026-11-22

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `4c2f8565e3537491b9212b8e4d92f6a255358579` (`main`, depth-1 clone)
**Disposable DB:** **none available in this sandbox.** `psql`, `pg_isready` and any PostgreSQL
server are absent, and the Docker daemon is not running. The environment contract for this run
forbids installing a database, so no container was provisioned. **No production contact.**
`SUPABASE_DB_URL` was never read. No migration and no approved plan was edited.

**Verdict: NOT CERTIFIED (BLOCKED).** The database rehearsal could not run, so chain safety is
**unverified** this run. What *could* run without a database — the scope-match validator, the
fail-closed guard suite, the verifier negatives, the offline schema checks, and explicit
validator negative controls — **all pass**. Local passes are not a substitute for applying the
chain to a real database and are not reported as certification.

**Claim status: `blocked`** (terminal — this run leaves no `in_progress` claim).
**Evidence:** `.artifacts/migration-rehearsal.json`.

> This report was created by an AI agent (OpenHands) on behalf of Avenize.

## Results

| Step | Result | Class |
| --- | --- | --- |
| Provision disposable PostgreSQL 15 | **BLOCKED (no database in sandbox)** | UNRESOLVED |
| Shim apply (`tests/database/ci_shim.sql`) | **BLOCKED (no database)** | UNRESOLVED |
| Fresh apply via `check_migration_apply.py` | **BLOCKED (no database)** | UNRESOLVED |
| Idempotency replay (second apply) | **BLOCKED (no database)** | UNRESOLVED |
| Missing-object baseline (live) | **BLOCKED (no database)** | UNRESOLVED |
| Prerequisites / privileges (live) | **BLOCKED (no database)** | UNRESOLVED |
| `tests/database/*.sql` suites | **BLOCKED (contract: not run here)** | UNRESOLVED |
| Scope match (`validate_convergence_plan.py`) | PASS (exit 0, 13/13 sha256, exact order) | TEST-CONFIRMED |
| Negative controls (hash / drop / reorder / missing file) | PASS (8 / 5 / 5 / 7, fail closed) | TEST-CONFIRMED |
| Guard suite (`test_convergence_guards.sh`) | PASS (21 / 0) | TEST-CONFIRMED |
| Verifier negatives (`test_verifier_negatives.sh`) | PASS (8 / 0) | TEST-CONFIRMED |
| Offline shadowed-table definitions | PASS (0 shadowed columns) | TEST-CONFIRMED |
| Offline repair coverage | PASS (330 = 330) | TEST-CONFIRMED |
| Offline schema drift | PASS (261 tables, 26 RPCs, 5 buckets backed) | TEST-CONFIRMED |
| Convergence gates wired into blocking CI | **FAIL (not invoked; only `paths:` filters)** | SOURCE-CONFIRMED |

## Findings

1. **Database rehearsal is blocked, not passed.** No `psql`/`pg_isready` and no running Docker
   daemon. `docker info` exits 1 (`/usr/bin/docker` client present, daemon unreachable). The
   contract says not to install one, so every database-dependent check is recorded BLOCKED.

2. **Scope match is exact.** `python3 scripts/validate_convergence_plan.py --quiet` exits 0: the
   proposed `reviewed_apply_set` equals the approved snapshot in order, and all 13 migrations
   re-hash to the approved SHA-256. This proves the reviewed set was not widened after review —
   it does **not** prove the set is safe to apply.

3. **The validator fails closed.** Fresh negative controls on throwaway copies (the real tree is
   read-only input):
   - mutate an approved migration SHA-256 → exit **8**
   - drop one entry from the proposed set → exit **5**
   - reorder the proposed set → exit **5**
   - name a migration not in the tree → exit **7**
   - unmodified copies → exit **0**

4. **The convergence gates are not wired into blocking CI.** `validate_convergence_plan.py` and
   `test_convergence_guards.sh` appear only as `paths:` filters in `schema-drift.yml`; no workflow
   runs them as a step. `check_migration_apply.py` is invoked by the `ci.yml` `database-tests` job,
   which requires a `postgres:15` service and a runner. A drifted reviewed set or a broken guard
   would therefore not block a PR. (Open PR #808 proposes wiring both gates; it is unmerged.)

5. **Static indicators suggest the replay is not idempotent — inference only.** The chain has 469
   files with 1,308 `CREATE POLICY`, 297 `CREATE TRIGGER`, 18 unguarded `CREATE TABLE`, and 6
   `CREATE TYPE` statements. PostgreSQL 15 has no `CREATE POLICY IF NOT EXISTS`, so a second
   apply is expected to error on policy/trigger re-creation. This is **INFERRED** from source; it
   was not observed this run and is not asserted as a failure.

6. **The missing-object scenario is structurally present.** The reviewed set declares tables with
   `CREATE TABLE IF NOT EXISTS` — `meeting_chat_messages`, `comment_attachments`,
   `demand_activity`, `lead_requests`, `sales_orders`. On an existing table that statement is a
   silent no-op and never adds missing columns. The behavioural rehearsal of that scenario needs a
   database and is BLOCKED.

## Blockers (reported, not repaired)

- **D1 (P0, BLOCKED)** — no database in sandbox; fresh apply, idempotency replay, live
  missing-object rehearsal and privilege checks could not run. Chain safety is unverified.
- **D2 (P1, SOURCE-CONFIRMED)** — convergence gates are not invoked by any workflow `run:` step.
- **D3 (P2, INFERRED)** — static DDL counts indicate replay is unlikely to be idempotent; needs a
  database to confirm.

## Prior-run context (not re-verified here)

Previous Automation C runs on this same candidate reported a non-idempotent replay (93/469 files
failing), a mutated grant/policy surface, and two replay-only security regressions. Those are
**prior-run observations**, not this run's evidence; this run could not confirm or refute them
because no database was available. They remain open and should be re-checked on the next run that
has a database. See issues #809 / #803 / #800-series and PR #808.

## Evidence boundary

- `SOURCE-CONFIRMED`: chain length, per-migration SHA-256, missing-object declarations, CI wiring,
  static DDL construct counts.
- `TEST-CONFIRMED`: scope match, guard suite, verifier negatives, offline schema checks, validator
  negative controls — each exit code captured in `.artifacts/migration-rehearsal.json`.
- `BROWSER-CONFIRMED`: none (not applicable).
- `SECURITY-CONFIRMED`: none this run (requires a database).
- `INFERRED`: replay non-idempotency from static indicators.
- `UNRESOLVED`: all live-database behaviour; GitHub Actions runner allocation (`runner_id=0`).
