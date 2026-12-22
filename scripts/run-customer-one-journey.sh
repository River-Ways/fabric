#!/usr/bin/env bash
# ============================================================
# Customer One journey — disposable database acceptance run
# ============================================================
# Applies the real migration chain to a THROWAWAY database and runs the
# journey suite.
#
# DESTRUCTIVE. Two independent safeguards are required:
#
#   1. explicit opt-in:      ALLOW_DESTRUCTIVE=1
#   2. an allowlisted name:  avenize_journey[_suffix]
#
# A disposable-looking DB_URL is NOT sufficient on its own. A localhost URL
# can reach a remote database through an SSH tunnel or port forward, so a
# hostname proves nothing about the server behind it. A URL target must
# therefore ALSO:
#   * carry an out-of-band marker table you created by hand
#     (create table public.avenize_disposable_marker();)
#     - an explicit human act that a valuable database will not have;
#   * contain nothing else;
#   * be local, and match the name allowlist.
# The script prints the server identity it can see and never drops objects in
# a URL target, so a wrong target is refused rather than wiped.
#
#   ALLOW_DESTRUCTIVE=1 bash scripts/run-customer-one-journey.sh
#   ALLOW_DESTRUCTIVE=1 DB_URL=postgres://postgres@localhost:5432/avenize_journey_x \
#     bash scripts/run-customer-one-journey.sh
# ============================================================
set -euo pipefail
export PGCONNECT_TIMEOUT="${PGCONNECT_TIMEOUT:-10}"

SUITE="tests/database/45_customer_one_journey.sql"
MIGRATIONS_DIR="${MIGRATIONS_DIR:-supabase/migrations}"
DB_NAME="${DB_NAME:-avenize_journey}"
NAME_RE='^avenize_journey(_[a-z0-9]+)?$'

if [[ "${ALLOW_DESTRUCTIVE:-}" != "1" ]]; then
  cat >&2 <<'MSG'
REFUSING TO RUN.

This script creates and destroys a database. Set ALLOW_DESTRUCTIVE=1 to
confirm you intend that, and check the target it prints before it proceeds.
MSG
  exit 2
fi

if [[ ! "$DB_NAME" =~ $NAME_RE ]]; then
  echo "REFUSING: DB_NAME '$DB_NAME' is not an allowlisted disposable name ($NAME_RE)." >&2
  exit 2
fi

if [[ -n "${DB_URL:-}" ]]; then
  # Refuse anything that is not plainly local, and refuse managed hosts outright.
  if [[ "$DB_URL" =~ (supabase\.(co|in)|pooler\.|amazonaws\.com|azure|googleapis|neon\.tech|render\.com|railway|heroku) ]]; then
    echo "REFUSING: DB_URL points at a managed host. This script is for local disposables only." >&2
    exit 2
  fi
  if [[ ! "$DB_URL" =~ (localhost|127\.0\.0\.1) ]]; then
    echo "REFUSING: DB_URL is not local. Disposable cloud targets are not supported by this script." >&2
    exit 2
  fi
  URL_DB="${DB_URL##*/}"; URL_DB="${URL_DB%%\?*}"
  if [[ ! "$URL_DB" =~ $NAME_RE ]]; then
    echo "REFUSING: DB_URL database '$URL_DB' is not an allowlisted disposable name." >&2
    exit 2
  fi
  marker=$(psql -w "$DB_URL" -tAc "select to_regclass('public.avenize_disposable_marker') is not null" 2>/dev/null || echo "f")
  if [[ "$marker" != "t" ]]; then
    cat >&2 <<'MSG'
REFUSING: no disposable marker in the target.

A hostname cannot prove the server behind a URL is disposable - an SSH tunnel
or port forward can reach a remote database from localhost. Create the marker
by hand in the database you intend to destroy, and run again:

    create table public.avenize_disposable_marker();
MSG
    exit 2
  fi
  others=$(psql -w "$DB_URL" -tAc "select count(*) from information_schema.tables where table_schema='public' and table_name <> 'avenize_disposable_marker'" 2>/dev/null || echo "?")
  if [[ "$others" != "0" ]]; then
    echo "REFUSING: target holds $others other public tables besides the marker. This script will not overwrite an existing database." >&2
    exit 2
  fi
  echo "target: $DB_URL (local, allowlisted, marked disposable)"
  echo "server identity as this session sees it:"
  psql -w "$DB_URL" -tAc "select '  database=' || current_database() || ' server_addr=' || coalesce(inet_server_addr()::text,'local-socket') || ' port=' || coalesce(inet_server_port()::text,'-') || ' started=' || pg_postmaster_start_time()" 2>/dev/null | sed '/^$/d'
  sysid=$(psql -w "$DB_URL" -tAc "select system_identifier from pg_control_system()" 2>/dev/null || echo "n/a")
  echo "  cluster system_identifier=$sysid"
  if [[ -n "${EXPECT_CLUSTER_ID:-}" && "$sysid" != "$EXPECT_CLUSTER_ID" ]]; then
    echo "REFUSING: EXPECT_CLUSTER_ID=$EXPECT_CLUSTER_ID but server reports $sysid." >&2
    exit 2
  fi
  psql_run() { psql -w "$DB_URL" "$@"; }
  prepare()   { :; }
else
  echo "target: local database '$DB_NAME' (will be DROPPED and recreated)"
  echo "server identity as this session sees it:"
  sudo -n -u postgres psql -w -tAc "select '  database=' || current_database() || ' server_addr=' || coalesce(inet_server_addr()::text,'local-socket') || ' started=' || pg_postmaster_start_time()" 2>/dev/null | sed '/^$/d'
  psql_run() { sudo -n -u postgres psql -w "$@"; }
  prepare()  { sudo -n -u postgres psql -w -q -c "drop database if exists $DB_NAME" -c "create database $DB_NAME"; }
fi

if [[ "${CHECK_ONLY:-}" == "1" ]]; then
  echo "CHECK_ONLY: target validation passed; nothing was created, dropped or applied."
  exit 0
fi

echo "==> preparing disposable database"
prepare

echo "==> applying ci_shim"
if [[ -n "${DB_URL:-}" ]]; then
  psql -w "$DB_URL" -q -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
else
  psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
fi

echo "==> applying migration chain"
ok=0; failed=0; total=0
for f in $(ls "$MIGRATIONS_DIR"/*.sql | sort); do
  total=$((total+1))
  # A missing or empty file is a hard error, never a silent success: psql
  # accepts empty input and exits 0, which would inflate the applied count.
  if [[ ! -f "$f" ]]; then echo "  MISSING: $f" >&2; failed=$((failed+1)); continue; fi
  if [[ ! -s "$f" ]]; then echo "  EMPTY: $f" >&2; failed=$((failed+1)); continue; fi
  if [[ -n "${DB_URL:-}" ]]; then
    if psql -w "$DB_URL" -q -v ON_ERROR_STOP=1 -f "$f" >/dev/null 2>&1; then ok=$((ok+1)); else failed=$((failed+1)); echo "  FAILED: $(basename "$f")"; fi
  else
    if psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$f" >/dev/null 2>&1; then ok=$((ok+1)); else failed=$((failed+1)); echo "  FAILED: $(basename "$f")"; fi
  fi
done
echo "    applied=$ok failed=$failed total=$total"
if [[ $failed -ne 0 || $((ok + failed)) -ne $total ]]; then
  echo "MIGRATION CHAIN INCOMPLETE — journey result would be meaningless" >&2
  exit 3
fi

echo "==> running the journey suite"
if [[ -n "${DB_URL:-}" ]]; then
  psql -w "$DB_URL" -q -v ON_ERROR_STOP=1 -f "$SUITE"
else
  psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$SUITE"
fi

echo "PASS: Customer One database journey"
