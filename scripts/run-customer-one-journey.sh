#!/usr/bin/env bash
# ============================================================
# Customer One journey — disposable database acceptance run
# ============================================================
# Applies the real migration chain to a THROWAWAY database and runs the
# journey suite. Never point this at production.
#
#   DB_URL=postgres://... bash scripts/run-customer-one-journey.sh
#
# With no DB_URL it provisions a local cluster database (needs a running
# PostgreSQL and sudo for the postgres superuser). The database is DROPPED
# at the start and the suite rolls back, so nothing survives the run.
# ============================================================
set -euo pipefail

SUITE="tests/database/45_customer_one_journey.sql"
DB_NAME="${DB_NAME:-avenize_journey}"

if [[ -n "${DB_URL:-}" ]]; then
  case "$DB_URL" in
    *localhost*|*127.0.0.1*|*"@db:"*|*"/postgres"*) ;;
    *) echo "REFUSING: DB_URL does not look disposable ($DB_URL). Never run this against production." >&2; exit 2 ;;
  esac
  psql_run() { psql "$DB_URL" "$@"; }
  prepare()   { psql "$DB_URL" -q -c "drop schema if exists public cascade" -c "create schema public"; }
else
  psql_run() { sudo -n -u postgres psql "$@"; }
  prepare() {
    sudo -n -u postgres psql -q -c "drop database if exists $DB_NAME" -c "create database $DB_NAME"
  }
fi

echo "==> preparing disposable database"
prepare

echo "==> applying ci_shim"
if [[ -n "${DB_URL:-}" ]]; then
  psql "$DB_URL" -q -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
else
  psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql
fi

echo "==> applying migration chain"
ok=0; failed=0
for f in $(ls supabase/migrations/*.sql | sort); do
  if [[ -n "${DB_URL:-}" ]]; then
    if psql "$DB_URL" -q -v ON_ERROR_STOP=1 -f "$f" >/dev/null 2>&1; then ok=$((ok+1)); else failed=$((failed+1)); echo "  FAILED: $(basename "$f")"; fi
  else
    if psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$f" >/dev/null 2>&1; then ok=$((ok+1)); else failed=$((failed+1)); echo "  FAILED: $(basename "$f")"; fi
  fi
done
echo "    applied=$ok failed=$failed"
[[ $failed -eq 0 ]] || { echo "MIGRATION CHAIN INCOMPLETE — journey result would be meaningless" >&2; exit 3; }

echo "==> running the journey suite"
if [[ -n "${DB_URL:-}" ]]; then
  psql "$DB_URL" -q -v ON_ERROR_STOP=1 -f "$SUITE"
else
  psql_run -q -d "$DB_NAME" -v ON_ERROR_STOP=1 -f "$SUITE"
fi

echo "PASS: Customer One database journey"
