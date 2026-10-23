#!/usr/bin/env bash
# build_prod_baseline.sh -- restore a production-derived baseline into an
# isolated PostgreSQL 17 database, reproducibly.
#
# The baseline is built from a pg_dump of production, NOT from the convergence
# plan's description of production. Testing a plan against the plan's own drift
# record cannot detect a plan that misdescribes production.
#
# Usage: build_prod_baseline.sh <dump.sql> <target-db> [psql-base-url]
set -uo pipefail
cd "$(dirname "$0")/.."

DUMP="${1:?usage: build_prod_baseline.sh <dump.sql> <target-db> [psql-base-url]}"
TARGET="${2:?}"
BASE_URL="${3:-postgresql://postgres@127.0.0.1:5442}"

fail=0
check() { if [ "$2" = "$3" ]; then printf '  ok   %-34s %s\n' "$1" "$3"; else printf '  FAIL %-34s expected %s, got %s\n' "$1" "$2" "$3"; fail=1; fi; }
q() { psql "$BASE_URL/$TARGET" -q -A -t -c "$1"; }

echo "== building baseline: $TARGET =="
psql "$BASE_URL/postgres" -q -c "DROP DATABASE IF EXISTS $TARGET;" >/dev/null 2>&1
psql "$BASE_URL/postgres" -q -c "CREATE DATABASE $TARGET;" >/dev/null 2>&1

# Supabase roles the dump GRANTs to. Bare Postgres lacks them and the restore
# would silently drop every grant, which would make the baseline useless for
# testing authorization.
psql "$BASE_URL/$TARGET" -q <<'SQL' >/dev/null 2>&1
DO $$ DECLARE r text; BEGIN
  FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role','authenticator',
      'supabase_admin','supabase_auth_admin','supabase_storage_admin',
      'supabase_functions_admin','supabase_realtime_admin','supabase_etl_admin',
      'supabase_read_only_user','supabase_replication_admin',
      'supabase_privileged_role','dashboard_user','pgbouncer','cli_login_postgres'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname=r) THEN
      EXECUTE format('CREATE ROLE %I NOLOGIN', r);
    END IF;
  END LOOP;
END $$;
GRANT anon, authenticated, service_role TO postgres;
SQL

# Schemas and extensions production actually has. `extensions` must exist before
# the restore: production column defaults call extensions.gen_random_bytes(), and
# without the schema every such CREATE TABLE fails.
psql "$BASE_URL/$TARGET" -q <<'SQL' >/dev/null 2>&1
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS private;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;
SQL

echo "== restoring $DUMP =="
psql "$BASE_URL/$TARGET" -q -f "$DUMP" >/dev/null 2>/tmp/baseline_restore.err
echo "  restore errors: $(grep -c ERROR /tmp/baseline_restore.err) (see /tmp/baseline_restore.err)"

echo "== fidelity vs production =="
check "public relations"  "545"  "$(q "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('r','v','m','p')")"
check "public functions"  "655"  "$(q "SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public'")"
check "public policies"   "1295" "$(q "SELECT count(*) FROM pg_policies WHERE schemaname='public'")"
check "public triggers"   "265"  "$(q "SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND NOT t.tgisinternal")"

if [ "$fail" -eq 0 ]; then echo "BASELINE OK"; exit 0; else echo "BASELINE INCOMPLETE -- fidelity gaps above must be explained"; exit 1; fi
