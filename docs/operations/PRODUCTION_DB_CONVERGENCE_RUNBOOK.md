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

Both must report ready. Then recheck tenant isolation and the affected RPC
signatures (the `save_meeting_decision` overload must resolve to a single
4-argument candidate) and the critical business journeys.

## Safety properties of `apply_convergence_plan.sh`

1. Refuses without a confirmed restorable backup (`BACKUP_CONFIRMED=yes`).
2. Refuses without `SUPABASE_DB_URL`; the value is never echoed.
3. `--dry-run` lists the exact set and touches nothing.
4. `ON_ERROR_STOP=1` per file; the loop halts on the first failure.
5. Append-only ledger records the applied set and the git HEAD.

## Known residual

The committed `20261008200500_shadowed_column_repair.sql` (330 columns / 51
tables) is a superset of what
`scripts/generate_shadowed_column_repair.py` now reproduces (264 / 41) — the
generator has regressed and `--check` fails. The committed file was preserved
because regenerating would DELETE 260 repair lines. Fixing the generator (or
aligning its inputs) is a separate, non-blocking follow-up; it does not affect
this apply.
