# Migration-safety rehearsal — 2026-11-23

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `4c2f8565e3537491b9212b8e4d92f6a255358579` (`main`, `--depth 1` clone)
**Disposable DB:** **none available in this sandbox.** `psql` and `pg_isready` are absent and the
Docker daemon is unreachable (`docker info` exits 1). The run environment contract forbids
installing a database here, so no container was provisioned and no retry was attempted.
**No production contact. `SUPABASE_DB_URL` was never read. No migration and no approved plan was
edited.**

**Verdict: NOT CERTIFIED (BLOCKED).** The chain was not applied to any database this run, so
chain safety and replay idempotency remain **unverified**. Everything that runs without a
database — the scope-match validator, the 21-guard fail-closed suite, five independent validator
negative controls with bracketing positive controls, and three offline schema checks — **passes**.
Local passes are not a substitute for applying the chain and are not reported as certification.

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
| 7. Negative controls | PASS — 21/21 guards, plus 5/5 independent controls | TEST-CONFIRMED |
| `tests/database/*.sql` suites | **BLOCKED** (contract: not run here) | UNRESOLVED |
| Offline shadowed-table / repair coverage / schema drift | PASS (0 shadowed, 330=330, 261 tables) | TEST-CONFIRMED |
| Convergence gates wired into blocking CI | **FAIL (not invoked by any workflow step)** | SOURCE-CONFIRMED |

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

3. **The validator fails closed, and the fixture is not the reason.** On a throwaway copy of the
   13 reviewed migrations plus plan and approved snapshot (real tree untouched), with positive
   controls run both before and after:

   | Control | Exit | Expected |
   | --- | --- | --- |
   | untouched fixture (positive) | 0 | 0 |
   | reorder `reviewed_apply_set` | 5 | 5 |
   | drop one entry | 5 | 5 |
   | mutate an on-disk migration's content | 8 | 8 |
   | delete a named migration file | 7 | 7 |
   | append an unapproved entry | 5 | 5 |
   | restore then re-run (positive) | 0 | 0 |
   | real tree, unmodified | 0 | 0 |

   The bracketing positive controls matter: a validator that fails everything is as useless as one
   that passes everything, so both directions were demonstrated.

4. **The chain depends on the shim for its roles.** `anon`, `authenticated` and `service_role` are
   created only by `tests/database/ci_shim.sql` (lines 39–45) — no migration creates them, while
   181 migration files reference `authenticated`, 35 `service_role` and 27 `anon`. Applying the
   chain to a bare `postgres:15` without the shim would therefore fail at the first role
   reference. This matches the documented method (shim first) and is a prerequisite-ordering fact,
   not a defect in the chain. `gen_random_uuid()` is used from `001` onward but is a PostgreSQL
   13+ core function, so it is **not** a missing-extension problem on PG15.

5. **Convergence gates are still not wired into blocking CI.** `scripts/validate_convergence_plan.py`
   appears in `.github/workflows/schema-drift.yml` only at lines 35 and 66, under `paths:`
   filters — never in a `run:` step. `scripts/test_convergence_guards.sh` is not referenced by any
   workflow. `scripts/check_migration_apply.py` is run at `.github/workflows/ci.yml:244`, inside a
   `database-tests` job that needs a `postgres:15` service and an allocatable runner. A drifted
   reviewed set or a broken guard suite would not block a pull request. (PR #808 / #817 propose
   wiring; both unmerged.)

6. **This candidate is not new.** `4c2f8565` is the same SHA rehearsed on 2026-11-22 in PR #811,
   which is still open with the same DB-blocked verdict. This run refreshes the offline evidence
   and the CI-wiring state; it adds no new candidate coverage. A human should consolidate the two
   rather than merge both.

7. **The approved scope still cannot be re-derived from committed inputs.** The approved snapshot's
   `generated_from` names `supabase/contract/verification_report.json`, which is not in the tree
   (gitignored). This is the provenance defect tracked by issue #614, not a new one, and it is why
   the scope-match PASS in finding 2 cannot be promoted to a certification.

## What this run does not claim

- The migration chain is safe to apply — unverified.
- The replay is idempotent — unverified.
- Any GitHub Actions workflow executed — `runner_id = 0` on this account means infrastructure
  BLOCKED, never PASS.
- Any live missing-object or privilege result — static proxies only.

## Reproduction

```
git clone --depth 1 https://x-access-token:<redacted>@github.com/akinsify00511-cpu/fabric.git
cd fabric && git rev-parse HEAD        # 4c2f8565e3537491b9212b8e4d92f6a255358579
bash scripts/test_convergence_guards.sh        # guards passed: 21 | failed: 0
python3 scripts/validate_convergence_plan.py   # exit 0, 13 entries
python3 scripts/check_shadowed_table_definitions.py
python3 scripts/check_shadowed_repair_coverage.py
python3 scripts/check_schema_drift.py
python3 scripts/check_migration_apply.py       # exit 1 — psql absent (BLOCKED)
```

Tool versions: Python 3.13.15, GNU bash 5.2.37, git 2.47.3, PostgreSQL none.

Input hashes (sha256):

| File | sha256 |
| --- | --- |
| `supabase/contract/convergence_plan.approved.json` | `1b9688dbcb366eb0b06edd9091d55cea9628bf47619e98027a840fe993966b43` |
| `supabase/contract/convergence_plan.json` | `9da198e92eb3e308bc8031161c8c70cf53203f6cf7297d490b4a0b74f881cd84` |
| `scripts/validate_convergence_plan.py` | `f427727b31fe0cc7d657f3bfb1f8ad2b10fb2706e3adb4934b77228653c052ee` |
| `scripts/test_convergence_guards.sh` | `28944dde929c2b6d5d56ae9267ad45029d73483302fd5b07f8aceb593a2486be` |

Machine-readable evidence: `.artifacts/migration-rehearsal.json`.
