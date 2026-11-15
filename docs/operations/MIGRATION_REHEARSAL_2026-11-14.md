# Migration-safety rehearsal — 2026-11-14

Automation C (database and migration safety rehearsal). **No production contact.**
Disposable `postgres:15` container only, destroyed after the run.

- Candidate SHA: `ac47415d0a2173cb35f27fc6c0da735d28c5ee85` (main, depth-1 clone)
- Database: PostgreSQL 15.20 (Debian 15.20-1.pgdg13+1), `postgres:15` image
- Verdict: **NOT CERTIFIED** · claim status: `blocked`
- Evidence: `.artifacts/migration-rehearsal.json`

| Step | Result | Class |
| --- | --- | --- |
| 2 chain apply (fresh disposable DB) | PASS — 466/466 cleanly | TEST-CONFIRMED |
| 3 raw SQL re-execution diagnostic (2nd apply) | **92/466 fail** | TEST-CONFIRMED |
| 4 missing-object baseline (`CREATE TABLE IF NOT EXISTS`) | **CONFIRMED** — existing table unchanged | TEST-CONFIRMED |
| 5 prerequisites / privileges | PASS — ext+roles present; 543/543 tables RLS on | TEST-CONFIRMED |
| 6 scope match (proposed == approved) | PASS — 13 == 13, order + sha256 match | TEST-CONFIRMED |
| 7 negative controls (reorder/drop/mutate) | PASS — all fail closed | TEST-CONFIRMED |
| convergence guards | PASS — 21/0 | TEST-CONFIRMED |
| verifier negatives | PASS — 8/0 | TEST-CONFIRMED |
| `tests/database/*.sql` suites | BLOCKED — not run per environment contract | BLOCKED |
| GitHub Actions runner | BLOCKED — runner_id=0, zero steps | BLOCKED |

## Interpretation and scope

The second pass invoked each migration file again directly with `psql -f`, without
using the Supabase migration-history mechanism. It demonstrates that the SQL files
are generally **not safe for blind repeated execution**. It does **not** establish
that a normal Supabase migration deployment replays already-applied versions:
migration history is specifically intended to prevent that. The repository's
`scripts/check_migration_apply.py` also explicitly requires an empty schema and
refuses to run when `businesses` or `staff` already exists.

Therefore, the 92 raw re-execution failures are a diagnostic observation, **not
by themselves a release blocker or proof of a broken migration runner**. The
appropriate next test is a disposable-database rehearsal through the same
migration-history mechanism used by the deployed Supabase workflow: first apply
the chain, then invoke the migration runner again and verify that no applied
version is re-executed and the schema/privilege/policy fingerprints remain
unchanged. That test has not been performed in this rehearsal.

## Confirmed SQL behavior requiring migration-author discipline

An existing table declared with `CREATE TABLE IF NOT EXISTS` does not gain columns
from the repeated CREATE statement (`AFTER_IF_NOT_EXISTS=id,name`). Explicit
`ALTER TABLE ADD COLUMN IF NOT EXISTS` does add the missing columns
(`AFTER_ALTER=id,name,category,created_at`). This is expected PostgreSQL behavior,
not a defect in migration history. Migration authors must use explicit ALTER
statements when evolving an existing table.

## Other evidence and limitations

- The raw SQL re-execution diagnostic recorded 87 "already exists", 3 return-type
  change, 1 function-not-unique, and 1 tenant RPC closure failure.
- The diagnostic also recorded a privilege-surface delta after raw re-execution:
  `service_role` grants +704, `authenticated` grants −54, policies −2. This
  shows why blindly rerunning DDL is unsafe; it is not evidence that the normal
  version-tracked runner produces those deltas.
- Fresh disposable PostgreSQL 15 chain apply: 466/466 clean.
- Database SQL suites and GitHub Actions execution were blocked/not run; no
  PostgreSQL 17 rehearsal is established by this artifact.
- No production contact, production credential read, migration application,
  approved-plan edit, or production write occurred.

No plan → report → plan reconstruction was performed. This PR remains draft and
**NOT CERTIFIED** until migration-history replay, PostgreSQL 17, database suites,
and independent review are completed.
