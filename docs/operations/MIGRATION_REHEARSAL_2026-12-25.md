# Migration-safety rehearsal — 2026-12-25

**Automation:** C — database and migration safety rehearsal
**Candidate:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main`, depth-1 clone)
**Evidence:** `.artifacts/migration-rehearsal.json`
**Verdict: NOT CERTIFIED.** The primary rehearsal could not run: this sandbox has no
database. The two high-severity replay defects measured on 2026-12-21 and 2026-12-24
are still present in the source at this candidate. No production contact; no
migration and no approved plan edited.

## What was executed

| Step | Result | Class |
| --- | --- | --- |
| Disposable PostgreSQL 15 | **BLOCKED** — `psql` absent (exit 127), `pg_isready` absent, docker client present but daemon socket absent | BLOCKED |
| Shim + full chain (`check_migration_apply.py`) | **BLOCKED** — needs `psql` on PATH | BLOCKED |
| Idempotency replay | **BLOCKED** — needs a database. Not re-measured | BLOCKED |
| Missing-object baseline | **PASS** — disposable fixture, no database | TEST-CONFIRMED |
| Prerequisites and privileges | **PARTIAL** — static only | SOURCE-CONFIRMED |
| Scope match vs approved snapshot | **PASS** — 13/13, exact order, all sha256 | TEST-CONFIRMED |
| Negative controls | **PASS** — 5/5 independent + 21/21 guards + 8/8 verifier negatives | TEST-CONFIRMED |

No database was installed and no container was pulled, per the environment
contract. A missing database is a verification gap, not a pass.

## Fresh evidence this run

- **Scope match:** `python3 scripts/validate_convergence_plan.py` → exit 0. The 13
  reviewed entries match `convergence_plan.approved.json` in order and in
  per-file sha256.
- **Independent negative controls** (temp copies only, real files never mutated):
  mutated approved hash → exit 8; dropped approved entry → exit 5; reordered set
  with identical members → exit 5; plan gained an unapproved entry → exit 5;
  unmutated baseline → exit 0. The validator fails on every mutation, so it is a
  control and not a rubber stamp.
- **Missing-object baseline, rehearsed:** a two-file fixture where `001` declares
  `widget(id)` and `002` re-declares `widget(id, colour)` with
  `CREATE TABLE IF NOT EXISTS`. `check_shadowed_table_definitions.py` exits 1 and
  names `colour`; recording the baseline makes it exit 0 (ratchet); an
  `ALTER TABLE … ADD COLUMN IF NOT EXISTS` repair makes it exit 0 with zero
  shadowed columns. The silent no-op is real and the repository guard detects it.
  In-tree: 74 tables declared more than once, 0 shadowed columns, 330/330 repair
  columns intact.
- **Prerequisites, static:** `postgis` is guarded (the `CREATE EXTENSION` block
  raises a NOTICE, geography columns are conditional on `pg_extension`);
  `cron`/`net`/`vault` scheduling is guarded by `to_regnamespace(...)`;
  `pgcrypto`, `ltree`, the three Supabase roles and the `auth`/`storage`/
  `supabase_migrations` schemas come from `tests/database/ci_shim.sql`.
  `gen_random_uuid()` is core in PG13+, so the late `CREATE EXTENSION pgcrypto` is
  not a prerequisite gap. Live grants remain UNRESOLVED without a database.

## Findings

1. **Replay is not idempotent (high, open).** 93/469 fail a second application.
   Carried forward from the measured runs (#1009, #1036); not re-measured here.
2. **Replay silently duplicates seed rows (high, open, SOURCE-CONFIRMED).**
   `20261003134400_commercial_marketplace_pricing.sql:32` declares
   `unique(product_code,currency,billing_cycle,region_code)` with the default
   `NULLS DISTINCT`, and lines 178–187 seed `region_code = null`, so the `ON
   CONFLICT` target at line 188 never matches and every replay inserts seven more
   `commercial_prices` rows — a money-adjacent table.
   `20260101000001_email_templates.sql:35` is a bare multi-row `INSERT` of three
   default templates with no `ON CONFLICT`.
3. **Replay regresses two security controls (high, open, tracked by #1036).**
   `041_business_insert_policy.sql:80` grants `ALL` on `user_xp` to `anon` and line
   97 re-creates `CREATE POLICY "Allow all on user_xp" … USING (true)`;
   `074_critical_rls_fix.sql` aborts before its repair on replay.
   `zz_rpc_role_authorization_closure.sql` aborts before its guarded redefinition
   of `public.intelligence_capacity(uuid)`.
4. **The convergence scope gate is still not in blocking CI (medium, open).** No
   step in any workflow runs `scripts/validate_convergence_plan.py` or
   `scripts/test_convergence_guards.sh`; both appear only in the `paths:` filters
   of `schema-drift.yml`, so changing them triggers a workflow that never checks
   them. Draft PR #995 proposes the missing job and has been open since
   2026-12-20. The gate passes on this candidate, so merging it is safe — merge is
   human-only.
5. **Five validator scripts are watched and never run (medium, new this run).**
   `schema-drift.yml` lists `validate_convergence_plan.py`,
   `approve_convergence_plan.py`, `probe_convergence_state.py`,
   `apply_convergence_plan.sh` and `verify_live_db.sh` in its path filters, and no
   workflow step in any file executes them. `scripts/test_verifier_negatives.sh`
   is in the same position (it passes 8/8 here). A path filter is not a gate.
6. **Static replay-hazard surface (low, INFERRED, upper bound).** Comments-stripped
   regex scan: 772 `CREATE POLICY` without a same-file `DROP POLICY IF EXISTS`,
   100 `CREATE INDEX` without `IF NOT EXISTS`, 6 `CREATE TYPE` without
   `IF NOT EXISTS`, 303 `INSERT INTO` without a following `ON CONFLICT`. This is a
   hazard surface, not a failure list — many of those statements sit inside
   `DO`/`EXCEPTION` blocks or are re-created after a `DROP` elsewhere, and 303
   inserts is far above the two tables measured as duplicating. Recorded as an
   indicator only.

## What is not claimed

- The migration chain was **not applied** this run. "Applies cleanly" is not
  re-asserted.
- Idempotency was **not re-measured**; the 93/469 figure is carried forward and
  labelled as carried forward.
- No workflow executed. GitHub Actions cannot allocate runners on this account
  (`runner_id = 0`, zero steps) — infrastructure BLOCKED, never PASS.
- No gate is certified. AI output is not proof of success.

## Authority

No production writes, no production migration, no production deployment, no
payment test. `SUPABASE_DB_URL` and every production credential were left unread.
No migration was edited; `convergence_plan.approved.json` is untouched. Merge is
human-only.
