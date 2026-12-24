# Migration-safety rehearsal — 2026-12-24

Automation C · repository `akinsify00511-cpu/fabric` · candidate `ee853666ec98fde08273db0f83dad35f6829b227` (main, depth-1 clone).

**Verdict: NOT CERTIFIED.** The chain applies cleanly once on a disposable PostgreSQL 15.20, but a second application is not idempotent (93/469 fail) and the replayed database loses two security controls. No production contact; `SUPABASE_DB_URL` was never read; no migration and no approved plan was edited.

Full machine-readable record: `.artifacts/migration-rehearsal.json` (run artifact, gitignored by design).

## What ran

| Step | Command | Exit | Result | Class |
| --- | --- | --- | --- | --- |
| Disposable PostgreSQL 15 | `sudo dockerd`, `docker run postgres:15` | 0 | 15.20 (150020), image `sha256:dc40939…` | TEST-CONFIRMED |
| Shim | `psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql` | 0 | `auth`/`extensions` present | TEST-CONFIRMED |
| Full chain | `python3 scripts/check_migration_apply.py` | 0 | 469/469 clean, 75 s | TEST-CONFIRMED |
| Idempotency replay | all 469 files again, `ON_ERROR_STOP=1` | — | 376 clean / 93 failed | TEST-CONFIRMED |
| Missing-object baseline | re-declare existing table with `CREATE TABLE IF NOT EXISTS` | 0 | new column silently not added | TEST-CONFIRMED |
| Shadowed-definition guards | `check_shadowed_table_definitions.py`, `check_shadowed_repair_coverage.py` | 0, 0 | 0 shadowed, 330 repair columns intact | TEST-CONFIRMED |
| Scope match | `python3 scripts/validate_convergence_plan.py` | 0 | 13/13, order + sha256 identical | TEST-CONFIRMED |
| Negative controls | 8 independent controls + `scripts/test_convergence_guards.sh` | 0 | 8/8, 21/21 | TEST-CONFIRMED |
| `tests/database/*.sql` | not run (environment contract) | — | BLOCKED | BLOCKED |
| Production / CI | none | — | BLOCKED (runner_id=0) | BLOCKED |

`psql` is absent from the sandbox and `apt-get install postgresql-client` failed, so the repo script was run unmodified against a documented `docker exec` psql shim. The client differs from CI; the script does not.

## Findings

1. **The chain is not idempotent.** 93 of 469 migrations fail on replay: 88 `already exists`, 3 `cannot change return type`, 1 duplicate function name, 1 tenant-guard assertion. Every file aborts on its first error under `ON_ERROR_STOP=1`, so nothing re-applied destructively — but the database is left partially replayed. All 13 reviewed convergence migrations replay cleanly.

2. **Replay regresses the `user_xp` write lockdown.** `041_business_insert_policy.sql` re-runs and re-creates the permissive `Allow all on user_xp` policy plus `GRANT ALL … TO anon`; `074_critical_rls_fix.sql` aborts at line 34, before its `user_xp` repair at line 118. Live probe on the replayed database: `SET LOCAL ROLE anon; INSERT INTO public.user_xp …` passed privilege and RLS checks and was rejected only by the `user_xp_user_id_fkey` foreign key.

3. **Replay leaves an unguarded SECURITY DEFINER RPC.** `zz_rpc_role_authorization_closure.sql` aborts at line 1520 on replay, so its guarded redefinition of `intelligence_capacity` at line 1672 never lands. `public.intelligence_capacity(uuid)` is left `prosecdef`, executable by `authenticated`, with no membership predicate — the exact condition the late closure migration asserts against.

4. **The clean 469/469 result does not cover `pg_net`, `pg_cron` or `postgis`.** They are absent from the container and the migrations guard their use, so outbound-HTTP, scheduled-job and geofence objects were silently skipped.

5. **Scope match and the validator's controls are sound.** The reviewed set equals the approved snapshot exactly, all 13 hashes verify, and the validator fails on mutation, drop, reorder and unapproved entries — with positive controls on both sides.

6. **Not measured:** the fresh single-apply comparison database timed out at 400 s (0 tables), so the replay-induced attribution in findings 2–3 rests on the replay failure list and migration source, not an A/B measurement. Recorded as UNRESOLVED, not inferred as a pass.

## What a human needs to decide

The replay failures are pre-existing debt, and repairing them means editing migrations — outside this automation's authority. The two security regressions are the reason this is not certified: on a database where the chain has been applied twice, `anon` can insert into `user_xp` and `authenticated` can call a `SECURITY DEFINER` RPC that accepts an arbitrary `p_business_id`.
