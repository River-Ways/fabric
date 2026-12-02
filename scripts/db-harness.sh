#!/usr/bin/env bash
# Disposable PostgreSQL 15 harness for database repair evidence.
#
# The container's /tmp is cleared between sessions, so a running instance is not
# a durable artifact — this script is. Rebuild takes ~40s after the tarball is
# cached under $ROOT/cache.
#
#   scripts/db-harness.sh start            # download if needed, initdb, start
#   scripts/db-harness.sh chain            # ci_shim + 001 + 013 + live shadowed shape
#   scripts/db-harness.sh run <file.sql>   # execute a test file, report PASS/FAIL
#   scripts/db-harness.sh stop             # stop and leave the data directory
#   scripts/db-harness.sh destroy          # stop and delete everything
#
# Socket only (listen_addresses=''), trust auth, never a production host.
set -euo pipefail

VER=15.20.0
ROOT=${HARNESS_ROOT:-/tmp/avenize-pg}
PORT=${PGPORT:-55432}
ARCH=$(uname -m)
TARBALL="postgresql-${VER}-${ARCH}-unknown-linux-gnu.tar.gz"
URL="https://github.com/theseus-rs/postgresql-binaries/releases/download/${VER}/${TARBALL}"
PGBIN="$ROOT/pg/bin"
export LD_LIBRARY_PATH="$ROOT/pg/lib"

start() {
  mkdir -p "$ROOT/cache"
  if [ ! -x "$PGBIN/postgres" ]; then
    [ -f "$ROOT/cache/$TARBALL" ] || curl -sL -o "$ROOT/cache/$TARBALL" "$URL"
    rm -rf "$ROOT/pg" && mkdir -p "$ROOT/pg"
    tar xzf "$ROOT/cache/$TARBALL" -C "$ROOT/pg" --strip-components=1
  fi
  if [ ! -d "$ROOT/data" ]; then
    "$PGBIN/initdb" -D "$ROOT/data" -U postgres --auth=trust >"$ROOT/initdb.log" 2>&1
  fi
  "$PGBIN/pg_ctl" -D "$ROOT/data" \
    -o "-p $PORT -k /tmp -c listen_addresses=''" -l "$ROOT/postgres.log" start >/dev/null
  sleep 1
  "$PGBIN/psql" -h /tmp -p "$PORT" -U postgres -tAc 'select version()'
}

psql_run() { "$PGBIN/psql" -h /tmp -p "$PORT" -U postgres -v ON_ERROR_STOP=1 "$@"; }

chain() {
  psql_run -q -f tests/database/ci_shim.sql
  psql_run -q -f supabase/migrations/001_initial_schema.sql
  psql_run -q -f supabase/migrations/013_notifications_calendar.sql
  # reproduce the live shadowed shape the migration under test exists to repair
  psql_run -q -c "
    create table if not exists public.comments (id uuid primary key default gen_random_uuid(), business_id uuid not null, created_at timestamptz not null default now());
    create table if not exists public.activity_timeline (id uuid primary key default gen_random_uuid(), business_id uuid not null, created_at timestamptz not null default now());
    create table if not exists public.file_attachments (id uuid primary key default gen_random_uuid(), business_id uuid not null, created_at timestamptz not null default now());
    create table if not exists public.organizations (id uuid primary key, name text not null);
    alter table public.businesses add column if not exists organization_id uuid references public.organizations(id);
    alter table public.staff add column if not exists is_active boolean default true;
    alter table public.staff add column if not exists active boolean default true;
    alter table public.staff add column if not exists member_kind text default 'staff';
    alter table public.staff add column if not exists full_name text;"
  psql_run -q -f supabase/migrations/20261008200000_shadowed_schema_column_repair.sql
  echo "chain applied"
}

run() {
  if psql_run -q -f "$1" 2>&1 | grep -v '^$'; then :; fi
  if psql_run -q -f "$1" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; exit 1; fi
}

stop()    { "$PGBIN/pg_ctl" -D "$ROOT/data" stop -m fast >/dev/null 2>&1 || true; echo "stopped"; }
destroy() { stop; rm -rf "$ROOT"; echo "destroyed $ROOT"; }

case "${1:-}" in
  start) start ;;
  chain) chain ;;
  run) run "${2:?usage: db-harness.sh run <file.sql>}" ;;
  stop) stop ;;
  destroy) destroy ;;
  *) sed -n '2,16p' "$0" ;;
esac
