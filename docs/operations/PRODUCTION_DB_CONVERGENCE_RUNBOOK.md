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
  mid-file. In the reviewed set this is handled by **ordering**: the residual
  column repair runs at position 6 and adds the columns, so `zzzaaa` at
  position 11 sees them.
- `zzzaaa_demand_capture.sql` has a **second, independent** failure mode on the
  drifted shape: its closing grants are written with bare function names
  (`REVOKE ALL ON FUNCTION demand_funnel FROM PUBLIC`), which raises
  `function name "demand_funnel" is not unique` once the stale zero-arg overload
  exists. Ordering does **not** help here — the file creates a second overload
  itself, and `ON_ERROR_STOP` aborts at the grants, after the functions exist but
  before any of them are granted. Fixed in the file (CL-47) by
  signature-qualifying all 14 grant statements. A fresh database never shows it,
  because only the one overload exists there.

## The reviewed, bounded change

`scripts/plan_migration_convergence.py` reads the drift reports and emits
`supabase/contract/convergence_plan.json`, whose `reviewed_apply_set` is the
exact set to apply — currently **23 migrations**:

- 14 bounded replays (objects genuinely absent),
- 4 column-repair migrations (the defining migration cannot add the columns
  because of `CREATE TABLE IF NOT EXISTS`),
- 4 closure migrations (the tenant/export/staff/org-unit boundaries),
- 1 overload-ambiguity closure (`save_meeting_decision` signature drift).

The set is **derived**, not hand-listed: regenerate it with
`python3 scripts/plan_migration_convergence.py` after any live re-probe, then
re-review and re-approve. It grew from 13 to 23 when the live reports were
refreshed on 2026-10-22; the additions include the two payment-settlement
migrations, so the approval gate is what keeps an unreviewed migration out of a
production apply. `UPGRADE_HAZARD_MIGRATIONS` in the planner adds one file the
client-role verifier cannot observe (see CL-47).

The 4th repair migration, `20261016120000_convergence_residual_column_repair.sql`,
is new: it adds the 10 drifted columns no existing repair covered
(`activity_timeline.entity_type`, `comments.entity_type`,
`cost_centers.name`, `demand_activity.{lead_id,action,entity_type,entity_id,details}`,
`business_branding.{custom_name,custom_tagline}`), with types copied verbatim
from the canonical declaring migrations. It is additive, idempotent,
forward-only, and never emits `NOT NULL` inline.

## Ordered procedure

### 1. Back up first (recovery before change)

**Do not run a production migration until the backup has been restored and
validated in an isolated target.** Production is PostgreSQL 17.6; use a pinned
PostgreSQL 17 client, and record `pg_dump --version`, `pg_restore --version`,
the server version, timestamp (UTC), source project reference, operator, and
archive size in the evidence ledger. Never put the connection URL or password
in a command literal, terminal transcript, repository file, or chat.

Use a protected environment with the database URL injected as a secret. Write
the archive outside the repository to a restricted directory with adequate
free space. A custom-format archive is preferred.

#### Connection failure recovery (important for shared pooler)

If the direct host `db.<project-ref>.supabase.co` does not resolve from an
IPv4-only machine, copy the **Session pooler** connection string from the
Supabase Dashboard's **Connect** panel. Do not invent the pooler hostname.

The shared Supavisor pooler uses a different username from the direct endpoint:
`postgres.<project-ref>`, not just `postgres`. Use the exact host copied from
the dashboard and port `5432` (session mode). A connection attempt to a shared
pooler with username `postgres` can fail even when the database password is
correct. See the [official connection guide](https://supabase.com/docs/guides/database/connecting-to-postgres)
and [password-authentication troubleshooting](https://supabase.com/docs/guides/troubleshooting/fatal-password-authentication-failed).

For `pg_dump` and migrations, Supabase recommends a direct connection where
reachable. The session pooler is the IPv4 fallback. If authentication still
fails after correcting the username, copy the connection details again and
check the current database password; percent-encode reserved characters in a
URI password. Never paste the URL or password into logs, GitHub, or chat.
Test connectivity with a harmless version query before starting a dump, and
only then run the backup commands below.


```sh
set -eu
umask 077
pg_dump --format=custom --no-owner --no-acl \
  --file "$BACKUP_DIR/avenize-pre-convergence.dump" "$SUPABASE_DB_URL"
sha256sum "$BACKUP_DIR/avenize-pre-convergence.dump" \
  > "$BACKUP_DIR/avenize-pre-convergence.dump.sha256"
sha256sum --check "$BACKUP_DIR/avenize-pre-convergence.dump.sha256"
pg_restore --list "$BACKUP_DIR/avenize-pre-convergence.dump" \
  > "$BACKUP_DIR/avenize-pre-convergence.toc"
test -s "$BACKUP_DIR/avenize-pre-convergence.toc"
```

Capture standard error separately and inspect every warning. A successful exit
code, checksum, and table-of-contents listing prove archive integrity checks
passed; **they do not prove the archive can be restored**.

Restore into a newly created, isolated disposable PostgreSQL 17 database that
cannot point at production. Use a dedicated restore role and an empty target
based on `template0`. Restore with `pg_restore --exit-on-error`; record the
command's exit status and sanitized logs. Never use `--clean` against production.
After restore, validate at minimum: expected schemas/tables; row counts for
representative critical tables; indexes; primary, unique, check and foreign-key
constraints and their validation state; triggers; functions and signatures;
extensions; large objects; and every sequence's `last_value` and
`is_called` state. Run the schema contract and representative application
queries against the isolated restore. Record expected vs actual counts and all
exceptions. Any unexplained warning, failed restore, or mismatch means STOP.

A PostgreSQL logical dump does **not** by itself back up every Supabase
component. Separately establish recovery/export procedures for Storage objects,
Auth configuration and provider settings, Edge Functions, project settings,
secrets, and other external integrations; never claim those are contained in
the database archive.

The Supabase dashboard's managed backups may be useful additional protection,
but do not treat their existence as proof of a downloadable, independently
restorable logical backup.

Only after the archive checksum, TOC inspection, isolated restore, deep
validation, and evidence review all pass may the backup be considered verified.
The `BACKUP_CONFIRMED=yes` flag is an acknowledgement, not evidence and not a
substitute for these steps.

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

On a fresh PostgreSQL 17 clone with a pinned PostgreSQL 17 client:

```
psql <clone> -f tests/database/ci_shim.sql
for f in supabase/migrations/*.sql; do psql <clone> -v ON_ERROR_STOP=1 -f "$f"; done
```

Then re-create the drift and apply only the reviewed set. Use
`scripts/rehearse_convergence_from_live.sh <container> <db>`, which **derives the
drift from the live reports** rather than a hand-maintained list, so it moves
with production. It recreates the current recorded drift — including the live
stale overloads and the renamed `record_financial_audit(p_action)` parameter,
the two hazards that only an upgrade exhibits — then refuses to continue unless
it can assert the drift exists (a rehearsal that cannot fail proves nothing).

**Result (2026-10-22):** PASS — the reviewed set applies without aborting and
the drift is fully recovered (all 15 objects, all 16 columns, both upgrade
hazards). **Negative control:** the same script FAILED before the CL-47 grant
fix, aborting at `zzzaaa_demand_capture.sql` with the production error. Same
script, same drift, opposite result — which is what makes the PASS meaningful.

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


## Mandatory pre-apply release gate (2026-10-17)

The production project was confirmed through a read-only query to run
PostgreSQL **17.6**. The earlier PostgreSQL 15 rehearsal is not production
backup/restore evidence. Re-run the complete rehearsal on PostgreSQL 17 and
retain its logs and version output.

Before any production DDL, require all of the following in the release record:

- [ ] PostgreSQL 17 client versions and live server version recorded.
- [ ] Production logical archive created outside the repository with restricted
      permissions; checksum verified; `pg_restore --list` succeeds.
- [ ] Archive restored into an isolated disposable PostgreSQL 17 database;
      restore exits successfully with no unexplained warnings.
- [ ] Deep restore validation passes for schema objects, indexes, constraints,
      triggers, functions/signatures, representative data, large objects,
      extensions, and sequence state.
- [ ] Recovery plan for Supabase Storage, Auth/provider configuration, Edge
      Functions, project configuration, and secrets is documented separately.
      **CL-21 remains OPEN**; see the evidence-grounded draft
      [external recovery addendum](./PRODUCTION_EXTERNAL_RECOVERY_ADDENDUM_2026-10-23.md).
      The addendum is a planning document, NOT a proven restore or an approval.
- [ ] The approved migration set and each migration SHA-256 match the committed
      manifest; **every migration in the CURRENT reviewed set** has been
      re-reviewed against the current live schema and any historical partial-apply
      state reconciled. No count from an earlier report constitutes approval.
- [ ] Export role matrix and cross-tenant denial tests pass on the isolated
      restored copy, including inactive staff and unauthorized roles.
- [ ] A human release owner explicitly approves the production apply window.

If any checkbox is missing, the production migration remains blocked. Never
weaken or bypass the backup guard, synthesize a successful evidence artifact,
or treat a dashboard backup indicator as an isolated restore test.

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



## The reviewed plan is stale — it predates the security repairs (2026-10-22)

`supabase/contract/convergence_plan.approved.json` is **not** an approved apply
set for the current tree. It was generated on 2026-10-16 from production drift
reports, and it omits every forward repair migration written since:

| Migration | Closes |
| --- | --- |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql` | function privilege escalation |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_payment_entitlement_schema_closure.sql` | payment/entitlement schema drift |
| `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_financial_audit_sink_definition.sql` | audit-sink definition gap |
| `20261020120000_platform_ops_dashboard_rpc_access.sql` | platform-ops grant boundary |

This is structural, not an oversight. `plan_migration_convergence.py` derives
`reviewed_apply_set` **only** from `verification_report.json` and
`column_drift_report.json` — what production is observed to be missing. A repair
migration that fixes code the drift report never mentions cannot enter the set.
The plan is therefore *internally* consistent and hash-pinned while being
incomplete with respect to the security work.

`validate_convergence_plan.py` now fails closed on this: exit **11** if any of
the three security-critical repairs is absent from the reviewed set. The apply
path inherits the refusal because it runs the validator first.

Do not regenerate the plan against the current (unavailable) production reports
to make the gate pass. The gate is meant to stay red until the plan is rebuilt
from a reviewed source state that includes these migrations and re-approved with
`approve_convergence_plan.py`. Applying the 13-migration set as-is would deploy
the schema repairs while silently skipping the privilege and payment closures.
