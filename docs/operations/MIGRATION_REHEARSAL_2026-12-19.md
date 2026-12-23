# Migration-safety rehearsal — 2026-12-19

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main`, depth-1 clone; unchanged since 2026-11-27)
**Disposable DB:** PostgreSQL **15.20** in a `postgres:15` container (image `sha256:788964e8…`), database `rehearsal` / `rehearsal2`. Destroyed at end of run.
**Authority:** disposable-database rehearsal only. No production contact. `SUPABASE_DB_URL` never read. No migration and no approved plan edited.
**Claim status:** `blocked` (terminal — no `in_progress` claim left behind).

## Verdict: NOT CERTIFIED

This run **provisioned a real PostgreSQL 15 database** and ran the full chain. The chain **applies cleanly (469/469)**, but **replay is not idempotent** (93/469 fail; two tables duplicate seed rows). That is a genuine, source-confirmed defect, so the chain is not certified safe to re-apply.

| # | Step | Result | Class |
| --- | --- | --- | --- |
| 1 | Provision disposable PostgreSQL 15 | **PASS** — 15.20, ready in 2s | TEST-CONFIRMED |
| 2 | Shim + full chain (`check_migration_apply.py`) | **PASS** — 469/469, exit 0 | TEST-CONFIRMED |
| 3 | Idempotency replay (2nd pass) | **FAIL** — 376 pass / 93 fail | TEST-CONFIRMED |
| 3b | Replay data effect (fresh DB, row-count diff) | **FAIL** — 2 tables gain duplicate rows, 0 lose rows | TEST-CONFIRMED |
| 4 | Missing-object baseline (`CREATE TABLE IF NOT EXISTS`) | **PASS** — live silent no-op reproduced; static 0 shadowed columns | TEST-CONFIRMED + SOURCE-CONFIRMED |
| 5 | Prerequisites and privileges | **PASS** — roles from shim; pg_cron/postgis guarded | TEST-CONFIRMED + SOURCE-CONFIRMED |
| 6 | Scope match vs approved snapshot | **PASS** — 13/13, exact order + sha256, exit 0 | TEST-CONFIRMED |
| 7 | Negative controls | **PASS** — guards 21/0; reorder/drop/append→5, hash→8 | TEST-CONFIRMED |

## Findings

1. **The chain applies from scratch.** `tests/database/ci_shim.sql` (exit 0) then `python3 scripts/check_migration_apply.py` applied **469/469** migrations with exit 0 in ~72s.

2. **Replay is not idempotent (P0, B1).** A second pass over the populated database: **376 pass, 93 fail** — 88 `already exists`, 3 `cannot change return type of existing function`, 1 tenant-RPC closure self-check raising `tenant rpc closure failed`, 1 other.

3. **Replay duplicates seed rows, and loses none.** On a fresh `rehearsal2`, row counts across **544** public tables were snapshotted before and after replay. Two tables changed, both upward:
   - `commercial_prices` 7 → 14 (`+7`) — top-level seed at `20261003134400_commercial_marketplace_pricing.sql:178` without `ON CONFLICT`.
   - `email_templates` 3 → 6 (`+3`) — top-level `INSERT … VALUES` at `20260101000001_email_templates.sql:35` without `ON CONFLICT`.
   No table decreased, so replay is **not destructive**, but it is **not repeatable**.

4. **`CREATE TABLE IF NOT EXISTS` is a silent no-op (missing-object baseline).** Live on the disposable DB: `CREATE TABLE demo_shadow(id int)` then `CREATE TABLE IF NOT EXISTS demo_shadow(id int, extra_col text)` emits `NOTICE … already exists, skipping` and leaves only `id`. `python3 scripts/check_shadowed_table_definitions.py` exits 0 with **74** re-declared tables and **0** shadowed columns. `comment_attachments` is declared twice (`20261008103000`, `20261008200000:256`) with column-identical definitions, so that re-declaration is benign.

5. **Prerequisites and privileges hold.** `anon`, `authenticated`, `service_role`, `postgres` exist (created by the shim; no migration issues `CREATE ROLE`). Installed extensions: `ltree 1.2`, `pgcrypto 1.3`, `plpgsql 1.0`. `pg_cron` and `postgis` are referenced only inside best-effort `DO/EXCEPTION` guards and are absent from the stock image; the chain still applies, but geofencing and scheduled-automation features stay inert until run on a PostGIS/pg_cron-capable Postgres (i.e. Supabase).

6. **Scope match is exact.** `python3 scripts/validate_convergence_plan.py` exits 0, printing the 13 reviewed migrations; the set is list-equal to `convergence_plan.approved.json` and every file re-hashes to the approved SHA-256.

7. **Negative controls pass.** `bash scripts/test_convergence_guards.sh` → 21 passed / 0 failed. Independent fixtures on a throwaway `REPO_ROOT`: positive 0, reorder 5, drop-last 5, append-unapproved 5, mutate-approved-hash 8, restored positive 0.

## Blockers

- **B1 (P0, TEST-CONFIRMED):** replay is not idempotent — 93/469 migrations fail on a second pass, and replay duplicates seed rows in `commercial_prices` and `email_templates`. Requires a migration fix; the chain was **not** edited here.
- **B2 (P1, SOURCE-CONFIRMED):** convergence gates are not wired into blocking CI. `validate_convergence_plan.py` appears only in `schema-drift.yml` `paths:` filters and `test_convergence_guards.sh` appears in no workflow — neither is a `run:` step. Existing open fix: PR #808.

## Unresolved

- Full `tests/database/*.sql` suites (RLS attack, payment E2E, tenant guards) were not run; this run covers chain apply, replay and the row-count experiment.
- Runtime behaviour of pg_cron/postgis-dependent features cannot be exercised on a stock `postgres:15` image.

## Reproduction

```
sudo docker run -d --name mig --rm -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=rehearsal -v "$PWD:/repo:ro" postgres:15
# psql wrapper runs psql inside the container (host has no psql):
#   psql -v ON_ERROR_STOP=1 -q -f /repo/tests/database/ci_shim.sql
#   python3 scripts/check_migration_apply.py     # with the wrapper on PATH
# second pass = replay; see .artifacts/logs/replay_idempotency.log and replay_rowcount_diff.json
```

Evidence: `.artifacts/migration-rehearsal.json`, `.artifacts/logs/chain_apply.log`, `.artifacts/logs/replay_idempotency.log`, `.artifacts/logs/replay_summary.json`, `.artifacts/logs/replay_rowcount_diff.json`, `.artifacts/logs/negative_controls.log`.
