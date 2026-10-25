# Database Recovery — Tested Restore Procedure

Status: **restore EXERCISED and verified 2026-10-25.** Supersedes the previous
"recovery unverified" state.

## 1. What was previously unknown, and what is now known

| Question | Before | Now |
|---|---|---|
| Is WAL archiving actually running? | assumed | **yes** — 46,607 segments archived, **0 failures**, last 2026-10-25T16:47Z |
| What is the archiving mechanism? | unknown | `archive_command = /usr/bin/admin-mgr wal-push` (WAL-G), `archive_mode=on`, `wal_level=logical`, `archive_timeout=120s` |
| Can a restore be performed at all? | unverified | **yes** — logical restore into an isolated target, **0 object differences** |
| Does the restored state match production? | unknown | **exact match**: 537 tables / 655 functions / 1295 policies, 0 diffs either direction |
| Does the security posture survive? | unknown | **yes** — 557 SECURITY DEFINER functions, 537 RLS-enabled tables, and the P0 export guard all intact |
| Is the restored database usable? | unknown | **yes** — RLS enforced, functions callable, guard enforces correctly |

## 2. Recovery mechanism: two distinct paths, only one testable here

**Path A — WAL-G / PITR (platform-managed).** Continuous archiving is confirmed
working. The restore itself is performed **inside Supabase's infrastructure** and
is not executable from a client connection: it requires the Supabase dashboard or
the Management API with `SUPABASE_ACCESS_TOKEN`. Neither is available in this
environment. The PITR **retention window** is a plan-level dashboard setting and is
not exposed via SQL, so it could not be read.

**Path B — logical backup + restore (fully testable, and what was exercised).**
`pg_dump --schema-only` against production succeeded (2.9 MB, 77,625 lines), and
restoring that into an isolated PostgreSQL 17 container produced an exact
structural match. This path is **proven** and is the one a runbook can rely on
today.

Path B proves the schema is recoverable and that a restore procedure works. It does
**not** prove Path A works, and it does not restore data. Both limits are stated
explicitly in §6.

## 3. Verified restore procedure (reproducible)

Prerequisites: `postgresql-client` (17.x matches the 17.6 production major),
Docker, and read access to `SUPABASE_DB_URL`.

```bash
# 1. Schema backup (no data leaves the machine)
pg_dump "$SUPABASE_DB_URL" --schema-only --no-owner --no-privileges \
  -f /tmp/restore_src_schema.sql

# 2. Isolated target — same major version as production (17.6 -> postgres:17)
docker run --rm -d --name restore-test \
  -e POSTGRES_PASSWORD=test -e POSTGRES_DB=restored postgres:17

# 3. PostGIS is REQUIRED. Stock postgres:17 does not ship it, and without it the
#    restore silently drops every PostGIS-dependent object (measured: 2 tables +
#    1 function, and 35 cascading errors). This step is not optional.
docker exec restore-test bash -c \
  "apt-get update -qq && apt-get install -y -qq postgresql-17-postgis-3"

# 4. Supabase role/schema shims (roles the dump references but stock PG lacks)
docker exec restore-test psql -U postgres -d restored -f /tmp/shim.sql

# 5. Restore
docker exec restore-test psql -U postgres -d restored \
  -v ON_ERROR_STOP=0 -f /tmp/restore_src_schema.sql

# 6. Reconcile (see §4)
```

## 4. Reconciliation checks — counts alone are NOT proof

The counts were used as a starting signal only. Equality was established by
**set comparison in both directions**, which is what catches an equal count with
different membership.

```sql
-- structural
select 'tables='||(select count(*) from pg_class c join pg_namespace n
         on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','p'))
   ||' functions='||(select count(*) from pg_proc p join pg_namespace n
         on n.oid=p.pronamespace where n.nspname='public')
   ||' policies='||(select count(*) from pg_policies where schemaname='public');
```

Then compare **object names**, not just totals:

- tables: `pg_class` where `relkind in ('r','p')` in `public`
- functions: `proname || '(' || pg_get_function_identity_arguments(oid) || ')'`
- RLS enabled: `relrowsecurity`
- SECURITY DEFINER functions: `prosecdef`
- grants: `has_function_privilege('authenticated', oid, 'EXECUTE')`

Result on 2026-10-25: **0 tables, 0 functions missing or extra; 557 SECURITY
DEFINER functions, 537 RLS tables and the P0 guard all identical.**

## 5. Failure modes found during the exercise

1. **PostGIS absence silently degrades the restore.** Stock `postgres:17` lacks
   PostGIS. `CREATE EXTENSION postgis` failed, and the two geofencing tables
   (`business_locations`, `field_visits`) plus `create_field_visit(...)` were
   dropped, cascading to 35 errors. Installing `postgresql-17-postgis-3` first
   reduced errors to **9**, all Supabase-managed extensions.
2. **`pg_cron`, `pg_net`, `supabase_vault` are Supabase-managed** and unavailable
   in stock PostgreSQL. Their 9 residual errors are expected and benign for a
   schema restore; they do **not** indicate data loss.
3. **My own error detection was wrong the first time.** I grepped `^ERROR`, but
   `psql -f` prefixes errors with `filename:line:`, so the real count was **35, not
   0**. Corrected to `grep -E 'ERROR:'`. A restore report that says "0 errors"
   must state the pattern it matched.
4. **Client tooling does not persist** in this environment — `psql`/`pg_dump` were
   absent at the start and had to be reinstalled.

## 6. Honest limits of this evidence

- **Data was not restored.** This exercise is `--schema-only`. A full restore
  including data was not performed, so data-recovery behaviour and duration are
  unmeasured.
- **Path A (WAL-G/PITR) was not exercised.** Archiving is confirmed healthy; the
  restore is not client-executable. Treat PITR as *available but still unproven*
  until a restore is performed from the dashboard into a throwaway project.
- **The PITR retention window is unknown** — a dashboard/plan setting, not
  readable via SQL. Without it, the true recovery point objective is unknown.
- **The isolated target is a local container**, not a Supabase project. It cannot
  send email, take payments, or reach production services — which is what makes it
  safe, but it also means Supabase-specific behaviour (auth, storage, edge
  functions) is out of scope.

## 7. To close the remaining gap

1. Read the PITR window from the Supabase dashboard (**Settings → Database →
   Backups**) and record it. This is the missing recovery-point objective.
2. Perform one dashboard-driven PITR restore into a **throwaway Supabase project**,
   then re-run the §4 reconciliation against it.
3. Record restore duration, and repeat with data included to measure a realistic
   recovery time.

**Residual risk if §7 is not done:** a schema-level recovery is proven and
reproducible; a point-in-time *data* recovery remains an untested assumption, and
its achievable recovery point is unknown.
