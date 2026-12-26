# Migration rehearsal — 2026-12-26

Automation C (database and migration safety rehearsal), charter `docs/agents/AUTONOMY_CHARTER.md`.

Candidate: `ee853666ec98fde08273db0f83dad35f6829b227` (`main`, depth-1 clone), chain of 469
migrations, filename-listing sha256 `50dc3ec7…a04` (unchanged since 2026-12-25).

**Verdict: NOT CERTIFIED.** The primary rehearsal — apply the chain, replay it, run
`tests/database/*.sql` — did not run, because this sandbox has no PostgreSQL server. Nothing
below is reported as a pass unless it actually executed.

Machine-readable evidence: `.artifacts/migration-rehearsal.json`.

## Results

| Step | Result | Evidence class |
| --- | --- | --- |
| Disposable PostgreSQL 15 | **BLOCKED** — `psql` and `pg_isready` absent (exit 127); docker client 29.10.2 present but no `/var/run/docker.sock` | BLOCKED |
| Shim + full chain (`check_migration_apply.py`) | **BLOCKED** — the script shells out to `psql` | BLOCKED |
| Idempotency replay | **BLOCKED** — not re-measured; the 93/469 figure is carried forward from #1009 / #1036 | BLOCKED (prior-run data) |
| Missing-object baseline | **PASS** — fixture plus in-tree scan | TEST-CONFIRMED |
| Prerequisites / privileges | **PARTIAL** — static ordering only; live grants unresolved | SOURCE-CONFIRMED / UNRESOLVED |
| Scope match vs approved snapshot | **PASS** — exit 0, 13/13, exact order and per-file sha256 | TEST-CONFIRMED |
| Negative controls | **PASS** — 24/24 in the committed suite, plus independent probes | TEST-CONFIRMED |
| `tests/database/*.sql` | **BLOCKED** | BLOCKED |
| Any workflow execution | **BLOCKED** — `runner_id = 0`, zero steps | BLOCKED |

## Negative controls

The committed suite grew from 21 to 24 controls this run. The three additions close gaps that
the charter's step 7 names explicitly and that the suite did not cover:

```
dropped one approved entry        exit 5   (was: untested)
same entries reordered            exit 5   (was: untested)
entry whose file is absent        exit 7   (was: untested)
```

Reordering keeps the same members, so a membership-only comparison would have passed it. It
now fails, and the exit-5 message says `same entries in a different order` instead of the
previously misleading `added=[] removed=[]`.

## Missing-object baseline, rehearsed rather than asserted

Fixture: `001` declares `widget(id)`; `002` re-declares `widget(id, colour)` with
`CREATE TABLE IF NOT EXISTS`. The second definition is a silent no-op, so `colour` never lands.

```
no baseline                                  exit 1   FAIL: new table(s) with shadowed columns: widget
baseline records the debt (ratchet)          exit 0
ALTER TABLE … ADD COLUMN IF NOT EXISTS       exit 0   repaired since baseline: widget, 0 shadowed
```

In-tree at this candidate: 74 tables declared more than once, 0 shadowed columns, 330/330
repair columns intact.

## Prerequisites

- `pg_net` and `pg_cron` are created inside `DO $$ … EXCEPTION WHEN OTHERS` blocks
  (`051_pg_net_pg_cron_scheduled_automations.sql:16,19-23,27-31`), so a bare `postgres:15`
  image that lacks them is a no-op, not a failure.
- 48 `cron.schedule` / `net.http_post` call sites sit inside plpgsql bodies; they run when the
  function runs, not when the migration applies.
- `tests/database/ci_shim.sql` (156 lines) supplies `pgcrypto`, `ltree`, the `auth`, `storage`
  and `supabase_migrations` schemas, the `supabase_realtime` publication, and the
  `anon`/`authenticated`/`service_role` roles that later `GRANT`s target.
- Whether those grants land correctly on a real database cannot be asserted here: UNRESOLVED.

## Blockers and what a human can do next

1. **No database (B1).** Apply chain, replay, and `tests/database` suites need a reachable
   PostgreSQL 15. Until then this run cannot certify anything about the chain beyond static
   reading.
2. **Replay is not idempotent (B2).** 93/469 as last measured. Two money-adjacent seed
   migrations duplicate rows on replay (`20261003134400_commercial_marketplace_pricing.sql`
   with `NULLS DISTINCT` on a `region_code = NULL` row, and `20260101000001_email_templates.sql`
   with a bare multi-row `INSERT`). Not repaired here: the chain is the artifact under test and
   editing a migration needs explicit review.
3. **The scope gate still is not in blocking CI (B3).** `validate_convergence_plan.py` and
   `test_convergence_guards.sh` appear only in `schema-drift.yml` path filters. Draft PR #995
   adds the database-free job that runs both. It is open and unmerged; merge is human-only, so
   this run did not duplicate it.
4. **No runner (B4).** `runner_id = 0` with zero steps. No CI job, including `migration-test`,
   is claimed to have executed.

## Not claimed

- The chain was **not applied**; "applies cleanly" is not re-asserted.
- Idempotency was **not re-measured**; 93/469 is labelled as prior-run data.
- No workflow executed. No gate is certified. AI output is not proof of success.

## Safety

- No production database touched; `SUPABASE_DB_URL` and every production credential left unread.
- No database installed, no container pulled, no migration edited, no plan or approved snapshot
  modified, no PR merged.
