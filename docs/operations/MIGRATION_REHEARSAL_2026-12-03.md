# Migration-safety rehearsal — 2026-12-03 (Automation C)

_This document was created by an AI agent (OpenHands) on behalf of Avenize, running Automation C._

- **Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`revert: remove unintended staging helper from main`)
- **Evidence branch:** `automation-c/migration-rehearsal-ee85366` (appended to open draft PR #834; candidate unchanged, no duplicate PR)
- **Verdict:** **NOT CERTIFIED**
- **Claim:** `status: "blocked"`, released at the end of the run — nothing is left `in_progress`
- **Production contact:** none. No production credential read.

## Step results

| # | Step | Result | Evidence class |
| --- | --- | --- | --- |
| 1 | Provision disposable PostgreSQL 15 | **BLOCKED** — no server, no `psql`, Docker daemon unreachable | UNRESOLVED |
| 2 | Shim + 469-migration chain (`check_migration_apply.py`) | **BLOCKED** — exit 1, `FileNotFoundError: 'psql'` | UNRESOLVED |
| 3 | Idempotency replay | **BLOCKED** — requires 1–2 | UNRESOLVED |
| 4 | Missing-object baseline (`business_branding`) | STATIC-CONFIRMED; runtime BLOCKED | SOURCE-CONFIRMED + UNRESOLVED |
| 5 | Prerequisites and privileges | STATIC-CONFIRMED; runtime BLOCKED | SOURCE-CONFIRMED + UNRESOLVED |
| 6 | Scope match vs approved snapshot | **PASS** — exit 0, 13/13 order + per-migration sha256 | TEST-CONFIRMED |
| 7 | Negative controls on the validator | **PASS** — guard suite 21/0, independent fixtures 11/11 | TEST-CONFIRMED |
| — | `tests/database/*.sql` suites | **BLOCKED** — environment contract forbids them here | UNRESOLVED |

## The probe (why the database steps are BLOCKED, not failed)

```
$ command -v psql        -> not found
$ command -v pg_isready  -> not found
$ command -v postgres    -> not found
$ timeout 12 docker info -> exit 1 (client present, daemon: no such file or directory)
$ python3 scripts/check_migration_apply.py
  FileNotFoundError: [Errno 2] No such file or directory: 'psql'   (exit 1)
```

The run's environment contract forbids installing a database or a `psql`-dependent suite in this
sandbox. No container was provisioned and no retry was attempted. These are a verification gap,
never a pass. `SUPABASE_DB_URL` was not read or used.

## What ran fresh this run

| Check | Command | Exit | Result |
| --- | --- | --- | --- |
| Scope match | `python3 scripts/validate_convergence_plan.py` | 0 | 13 entries, exact order, 13/13 sha256 |
| Guard suite | `bash scripts/test_convergence_guards.sh` | 0 | 21 passed / 0 failed |
| Independent sha256 recompute | static harness over approved set | 0 | 13/13 match from disk |
| Negative controls | `bash .artifacts/negative_controls.sh` | 0 | 11/11 expected exit codes, bracketed by positive controls |
| Shadowed tables | `python3 scripts/check_shadowed_table_definitions.py` | 0 | re-declared tables / 0 shadowed columns |
| Repair coverage | `python3 scripts/check_shadowed_repair_coverage.py` | 0 | committed coverage intact |
| Schema drift | `python3 scripts/check_schema_drift.py` | 0 | frontend references backed by migrations |

Negative-control exit codes (each must fail closed): reorder → 5, drop entry → 5, append unapproved → 5,
tampered migration content → 8, missing migration file → 7, mutated approved hash → 8, unparseable
plan → 2, duplicate entries → 4, path traversal → 9. Positive control before and after → 0.

## Static indicators (not a replay result)

`CREATE POLICY` 1308, `CREATE TRIGGER` 298, unguarded `CREATE TABLE` 18, `CREATE TYPE` 6,
`CREATE INDEX` (unguarded) 101. PostgreSQL 15 has no `CREATE POLICY IF NOT EXISTS` or
`CREATE TRIGGER IF NOT EXISTS`, so a second apply is **likely** to fail. This is INFERRED from the
tree, not measured; replay idempotency is UNRESOLVED this run.

Missing-object baseline: `business_branding` is declared with `CREATE TABLE IF NOT EXISTS` in
`012_custom_branding.sql`, `022_business_branding.sql` and `041_business_insert_policy.sql`. The 20
columns added in 022 are absent from 012, so 022 is a silent no-op by design of `IF NOT EXISTS`.
`20261008200500_shadowed_column_repair.sql` guards on `to_regclass` and adds each with
`ADD COLUMN IF NOT EXISTS`. Runtime success of those ALTERs is **not** tested here.

Prerequisites: the shim (`tests/database/ci_shim.sql`) creates `anon`, `authenticated`, `service_role`;
no migration creates a role, while migrations reference them (186/318/49). Extension creation is
guarded (`IF NOT EXISTS` or `DO/EXCEPTION`). Live ordering is **not** tested here.

## CI observation on this head (fresh probe)

A workflow run was created for the claim commit `ebcbc02` on this branch. Its job reports
`runner_id: 0`, `runner_name: ""`, 0 steps, ~2 s to `failure` — the run failed **before runner
allocation**. This is infrastructure BLOCKED and is not a code signal. Actions still cannot allocate
runners for this account; no billing change was made.

## Blockers (reported, not repaired)

- **B1 (P0, INFRASTRUCTURE-BLOCKED)** — no PostgreSQL server, `psql` or reachable Docker daemon in the sandbox. Steps 1–3 and the runtime halves of 4–5 are UNRESOLVED.
- **B2 (P1, SOURCE-CONFIRMED)** — `validate_convergence_plan.py` and `test_convergence_guards.sh` are still not invoked by any workflow `run:` step; a drifted reviewed set would not block a PR. `check_migration_apply.py` is wired at `ci.yml:244` but that job needs a hosted runner.
- **B3 (P2, INFERRED)** — static DDL counts indicate replay is unlikely to be idempotent; needs a disposable database to confirm.
- **B4 (P0, open, issue #614)** — the approved snapshot's provenance is a placeholder drift report plus a missing `verification_report.json`; convergence approval cannot be independently re-derived. Unchanged by this run.

## Relationship to issue #808

PR #808 was an attempted fix to wire both convergence gates into the blocking `schema-drift` job.
It is still open and unmerged, so the gate remains unwired in `main`. This run does not edit workflows
(a scope decision for a human); B2 stands until that PR or an equivalent is merged and the run is
observed to execute.

## Safety

No migration, approved plan, contract or workflow was edited. No production write, migration
application, deployment or payment. No check was deleted, weakened or shrunk, and no unexecuted
check is reported as a pass. No previous run's `GO` was carried forward; today's database-free checks
were re-executed rather than copied from the 2026-12-02 evidence.
