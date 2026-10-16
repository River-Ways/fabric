# Production Database Convergence Runbook

Status: **BLOCKED** — the change is prepared, rehearsed and fail-closed, but not
applied. Applying requires `SUPABASE_DB_URL`, which is not available in the
build environment.

This runbook replaces the former instruction to "run
`scripts/apply_migrations_live.sh`", which blind-replayed all 465+ migrations
against a hand-managed production database. That is not a reviewed change and
was correctly rejected.

## Why the full chain must not be replayed

Production has been hand-managed, so its schema history differs from a fresh
database. A migration that succeeds on a clean database can conflict with
existing production objects or data. Concretely, measured on a rehearsal
database:

- `zzzaaa_demand_capture.sql` **fails** on the drifted shape with
  `column "lead_id" does not exist`, because `demand_activity` already exists
  (so its `CREATE TABLE IF NOT EXISTS` is a no-op) while a later statement in
  the same file references the column. Replaying the whole chain would abort
  mid-file.

## The reviewed, bounded change

`scripts/plan_migration_convergence.py` reads the drift reports and emits
`supabase/contract/convergence_plan.json`, whose `reviewed_apply_set` is the
exact set to apply — currently **13 migrations**:

- 9 bounded replays (objects genuinely absent),
- 4 column-repair migrations (the defining migration cannot add the columns
  because of `CREATE TABLE IF NOT EXISTS`),
- 1 overload-ambiguity closure (`save_meeting_decision` signature drift).

The 4th repair migration, `20261016120000_convergence_residual_column_repair.sql`,
is new: it adds the 10 drifted columns no existing repair covered
(`activity_timeline.entity_type`, `comments.entity_type`,
`cost_centers.name`, `demand_activity.{lead_id,action,entity_type,entity_id,details}`,
`business_branding.{custom_name,custom_tagline}`), with types copied verbatim
from the canonical declaring migrations. It is additive, idempotent,
forward-only, and never emits `NOT NULL` inline.

## Ordered procedure

### 1. Back up first (recovery before change)

```
pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
# or Supabase Dashboard -> Project Settings -> Database -> Backups -> Create
```

Confirm the restore path before continuing. Do not proceed without it — the
apply script refuses unless `BACKUP_CONFIRMED=yes`.

### 2. Reconcile the exact drift

```
python3 scripts/plan_migration_convergence.py
```

Review `reviewed_apply_set` and the per-item `replay_safety` reasons. Every item
is either a bounded replay, a targeted repair, or a closure. If any item is
classified `NEEDS_REVIEW` with a destructive-DDL reason, stop and inspect it.

### 2b. Approve the reviewed set (once, after review)

```
python3 scripts/approve_convergence_plan.py
```

This pins the reviewed set AND a sha256 of every named migration into
`supabase/contract/convergence_plan.approved.json`. From then on the apply
script refuses to run if the plan or any migration file changes, so what was
reviewed is what is applied. Re-run approval deliberately if the set must change.

### 3. Rehearse against a production-shaped clone

On a fresh `postgres:15`:

```
psql <clone> -f tests/database/ci_shim.sql
for f in supabase/migrations/*.sql; do psql <clone> -v ON_ERROR_STOP=1 -f "$f"; done
```

Then re-create the drift (drop the drifted columns, add the stale 3-arg
`save_meeting_decision`) and apply only the reviewed set. This has been done:
all 13 apply cleanly and the drift is fully recovered (1 overload, all 8
objects, all 16 columns).

### 4. Apply

```
SUPABASE_DB_URL=... BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
```

The script stops on the first unexpected failure, writes
`supabase/convergence_apply_ledger.txt` recording the git HEAD, and prints the
verification command. Review the plan first with `--dry-run`.

### 5. Verify

```
scripts/verify_live_db.sh
APP_URL=https://app.avenize.com scripts/verify-production.sh
```

Both must report ready. **Schema convergence alone is not "recovery complete"** —
the acceptance checklist below reuses the existing checks; no new framework is
introduced. Every line must pass before the release decision is revisited.

| Acceptance criterion | Existing check (reuse) |
|---|---|
| Migration checksums match the approved set | `scripts/validate_convergence_plan.py` (sha256, fail-closed) |
| Each file applied atomically | `apply_convergence_plan.sh --single-transaction`; ledger `cause=sql_error` vs `cause=indeterminate` |
| Historical partial-apply reconciled | `scripts/probe_convergence_state.py` (outcome-based, fails closed) **before** resuming |
| Final DB contract (objects + signatures) | `scripts/verify_live_db.sh`; `save_meeting_decision` resolves to a single 4-arg candidate |
| Scoped + full export authorization | `tests/database/30_export_authorization.sql`, `40_export_runtime_context.sql` (roles, tenant isolation) |
| Tenant isolation | cross-organisation denial cases in the above + `tests/database/32_tenant_rpc_authorization.sql` |
| Browser CORS / preflight | `verify_production_contract.py` `browser_preflight_ok` (live OPTIONS); `edgeFunctionRuntimeContract.test.ts` |
| Error responses | live probes in `verify-production.sh` (non-2xx paths) |
| Deployment verified (served commit) | `scripts/verify-cloudflare-production.mjs`; `verify-production.sh` Frontend check |

Then recheck the critical business journeys end to end (find → act → persist →
retrieve after refresh → related screens reflect the change).

## Safety properties of `apply_convergence_plan.sh`

1. The set comes from `scripts/validate_convergence_plan.py`, which is
   **fail-closed**: an unparseable, missing, malformed, duplicated,
   unapproved, or hash-changed plan all exit NONZERO and nothing is applied.
2. An **empty** set is accepted only when `--verify-live` has independently
   proven the database is already converged (`scripts/probe_convergence_state.py`).
   A missing prerequisite or unreachable database is NOT convergence.
3. Refuses without a confirmed restorable backup (`BACKUP_CONFIRMED=yes`).
   That flag is an acknowledgement, not proof — take and verify the backup.
4. Refuses without `SUPABASE_DB_URL`; the value is never echoed, and captured
   failure output is sanitized (URL/password/host redacted) before printing.
5. `--dry-run` validates and lists the set, touches nothing, writes no ledger.
6. `ON_ERROR_STOP=1` **and `--single-transaction`** per file; halts on the first
   failure. Each FILE is atomic: a statement failing midway rolls back the whole
   file, so a FAILED file cannot leave earlier statements committed while the
   ledger records it as not applied. Every reviewed migration is transaction-safe
   (no `CONCURRENTLY` / `ALTER TYPE ... ADD VALUE` / `VACUUM` / `CREATE DATABASE`,
   no in-file transaction control).
7. Append-only ledger records the git HEAD, each migration's sha256, timestamp
   and outcome. A FAILED file is classified by **psql exit code**, because the two
   failure classes are not equivalent:
   - **exit 3 (SQL error)** — `--single-transaction` rolled the whole file back;
     the ledger records "did NOT reach the database". Re-run that file **in full**.
   - **exit 1/2 (psql fatal or connection lost)** — the state is **INDETERMINATE**:
     the client cannot know whether the COMMIT was applied server-side. The ledger
     says so and instructs reconciliation against live **before** re-running.
   Atomicity is certain only for the first class. Do not read "atomic file" as a
   guarantee about a dropped connection.

### Ambiguity on connection loss (must be reconciled, not assumed)

Even with per-file atomicity, a connection that drops around COMMIT can leave the
client unable to tell whether the transaction landed. Exit-code classification
surfaces this; it does not resolve it. Before resuming, establish the true state
from the database itself — never from the exit code or the ledger alone:

1. Run `python3 scripts/probe_convergence_state.py` (outcome-based: contract +
   column drift against live, fails closed). It reports what remains, independent
   of which file committed.
2. Check the specific objects the interrupted file was meant to create/alter with
   a direct read (`to_regclass`, `\df`, `information_schema.columns`).
3. Only then resume: re-run the file **in full** if its objects are absent, or
   record it as already-applied if they are present and correct.

Guards are covered by `scripts/test_convergence_guards.sh` (17 controlled
failure modes) and `tests/frontend/lib/convergenceGuards.test.ts`.


## Known residual

Measured 2026-10-16: the committed `20261008200500_shadowed_column_repair.sql`
repairs **330** columns across 51 tables, while
`scripts/generate_shadowed_column_repair.py --print` reproduces only **259**
across 49. Regenerating the file would therefore **DELETE 71 repair columns** —
and an earlier run of this session did exactly that, silently rewriting the
committed migration (272 lines removed), which had to be restored with
`git checkout`.

`scripts/check_shadowed_repair_coverage.py` now guards this as a **ratchet**:
`scripts/shadowed_repair_coverage_baseline.json` records the committed per-column
set and the check fails if any baseline column disappears. It reports the
generator gap informationally. Fixing the generator's drift is a separate,
non-blocking follow-up; do NOT regenerate the committed file until then.

This is bounded and does not affect the convergence apply.


