# Migration-safety rehearsal — 2026-12-01

**Automation:** C — Database and migration safety rehearsal
**Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main`, depth-1 clone)
**Verdict:** **NOT CERTIFIED** — database rehearsal BLOCKED
**Evidence:** `.artifacts/migration-rehearsal.json`, `.artifacts/claims/migration-rehearsal.claim.json`, `.artifacts/logs/*`
**Production contact:** none. No production credential read, no migration or contract file edited.

## Result table

| # | Step | Result | Class |
| --- | --- | --- | --- |
| 1 | Provision disposable PostgreSQL 15 | BLOCKED | UNRESOLVED |
| 2 | Shim + 469-migration chain via `check_migration_apply.py` | BLOCKED | UNRESOLVED |
| 3 | Idempotency replay of the chain | BLOCKED | UNRESOLVED |
| 4 | Missing-object baseline (`CREATE TABLE IF NOT EXISTS` no-op) | STATIC-CONFIRMED / LIVE-BLOCKED | SOURCE-CONFIRMED + UNRESOLVED |
| 5 | Prerequisites and privileges | STATIC-CONFIRMED / LIVE-BLOCKED | SOURCE-CONFIRMED + UNRESOLVED |
| 6 | Scope match vs approved snapshot | PASS | TEST-CONFIRMED |
| 7 | Negative controls on the validator | PASS | TEST-CONFIRMED |

## Why the database steps are BLOCKED

```
command -v psql        -> not found
command -v pg_isready  -> not found
command -v postgres    -> not found
docker info            -> exit 1, cannot connect to unix:///var/run/docker.sock
python3 scripts/check_migration_apply.py -> exit 1, FileNotFoundError: [Errno 2] No such file or directory: 'psql'
```

The run environment contract forbids installing a database in this sandbox, so no
instance was provisioned, nothing needed destroying, and `tests/database/*.sql`
suites were not run. A missing database is a verification gap, not a pass.

The repository's own rehearsal path is equally unavailable for this candidate:
`ci.yml` runs are `46201544801` (2026-11-28) and `45901439889` (2026-11-26), and in
both the `Migrations Apply Clean` job reports `runner_id=0`, `runner_name=""`,
`0 steps`, conclusion `failure`. Per the charter that is infrastructure BLOCKED,
never evidence that the chain applies.

## What did run (exit codes as observed)

| Command | Exit |
| --- | --- |
| `bash scripts/test_convergence_guards.sh` | 0 — `guards passed: 21 \| failed: 0` |
| `python3 scripts/validate_convergence_plan.py` | 0 — 13 entries in order |
| `bash .artifacts/negative_controls.sh` | 0 — `controls passed: 11 \| failed: 0` |
| `python3 scripts/check_shadowed_table_definitions.py` | 0 — 74 re-declared tables, 0 shadowed columns |
| `python3 scripts/check_shadowed_repair_coverage.py` | 0 — baseline 330 == committed 330 (generator 259) |
| `python3 scripts/check_schema_drift.py` | 0 — 261 tables, 26 RPCs, 5 buckets all backed by migrations |
| `python3 scripts/check_migration_apply.py` | 1 — `psql` absent (BLOCKED) |

Scope match: the proposed set equals the approved snapshot exactly, order included,
and all 13 per-migration sha256 hashes recompute to the approved values. That
proves the reviewed set was not widened after review. It does **not** prove the
set is safe to apply.

Negative controls (disposable `REPO_ROOT`, real tree untouched): reorder → 5,
drop entry → 5, append unapproved → 5, tamper migration content → 8, delete named
migration → 7, mutate approved hash → 8, unparseable plan → 2, duplicates → 4,
path traversal → 9, with a positive control (exit 0) before and after. A validator
that passes everything is not a control; this one fails closed on every mutation.

## Static rehearsal of the documented missing-object scenario

`business_branding` is declared with `CREATE TABLE IF NOT EXISTS` three times
(`012_custom_branding.sql`, `022_business_branding.sql`,
`041_business_insert_policy.sql`). 022 declares 20 columns absent from 012
(`address`, `brand_name`, `brand_pattern`, `brand_story`, `brand_video_url`,
`button_style`, `email`, `heading_font`, `headquarters`, `industry`,
`is_published`, `og_image_url`, `phone`, `published_at`, `secondary_color`,
`social_links`, `tagline`, `team_size`, `website`, `year_founded`). PostgreSQL
honours the first `CREATE`, so 022 is a silent no-op and adds no column. The
reviewed repair migration `20261008200500_shadowed_column_repair.sql` guards on
`to_regclass('public.business_branding')` and adds each column with
`ADD COLUMN IF NOT EXISTS`; statically it covers 20/20. Runtime success of those
`ALTER`s is NOT tested here.

## New observation this run

`scripts/validate_convergence_plan.py` documents exit 3 for "plan is not valid
JSON", but `_load_json(PLAN, 2)` emits **2** for that case; exit 3 is only
reachable through a missing/wrong-typed `reviewed_apply_set` key (confirmed: a
plan of `{}` exits 3). Fail-closed behaviour is intact — every mutation still
exits nonzero — so this is a documentation/exit-code drift, not a safety hole.
Filed here rather than patched, because the validator is a reviewed gate and a
change to it is a scope decision, not an evidence task.

## Blockers

| ID | Severity | Blocker |
| --- | --- | --- |
| B1 | P0 | No PostgreSQL server, no `psql`, no reachable Docker daemon. Apply, idempotency replay, runtime missing-object repair and privilege ordering are unproven. |
| B2 | P1 | `validate_convergence_plan.py` appears only in `paths:` filters of `schema-drift.yml`; `test_convergence_guards.sh` appears in no workflow. Neither is a `run:` step, so a drifted reviewed set would not block a PR. |
| B3 | P2 | Static DDL counts (1308 `CREATE POLICY`, 298 `CREATE TRIGGER`, 647 `CREATE TABLE IF NOT EXISTS`, unguarded `CREATE TABLE`/`CREATE TYPE`) make replay non-idempotency likely under PG15. INFERRED — needs a database. |

## Deduplication

The candidate SHA is unchanged since 2026-11-27 and open draft PR #834 already
carries candidate-bound evidence for this exact commit. Every database-free check
was re-run fresh today and the evidence was appended to that branch instead of
opening a fifteenth near-identical issue or a duplicate PR. No issue claim is left
`in_progress`: `.artifacts/claims/migration-rehearsal.claim.json` is released with
`status: "blocked"`.

## To close this

1. Run `ci.yml`'s `database-tests` job on a runner that can be allocated — it
   already applies the shim, then `check_migration_apply.py`.
2. Replay the chain a second time with a `psql` loop (a second
   `check_migration_apply.py` run will not do: it refuses an already-migrated
   database by design).
3. Bind `validate_convergence_plan.py` and `test_convergence_guards.sh` into a
   blocking `run:` step (human scope decision).
