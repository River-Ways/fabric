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
# A disposable-looking DB_URL is NOT sufficient on its own, so a URL target
# must ALSO be local, must match the name allowlist, and must be empty
# (this script never drops objects in a URL target).
#
#   ALLOW_DESTRUCTIVE=1 bash scripts/run-customer-one-journey.sh
#   ALLOW_DESTRUCTIVE=1 DB_URL=postgres://postgres@localhost:5432/avenize_journey_x \
#     bash scripts/run-customer-one-journey.sh
# ============================================================
set -euo pipefail

SUITE="tests/database/45_customer_one_journey.sql"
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
  existing=$(psql "$DB_URL" -tAc "select count(*) from information_schema.tables where table_schema='public'" 2>/dev/null || echo "?")
  if [[ "$existing" != "0" ]]; then
    echo "REFUSING: target already contains $existing public tables. This script will not overwrite an existing database." >&2
    exit 2
  fi
  echo "target: $DB_URL (empty, local, allowlisted)"
  psql_run() { psql "$DB_URL" "$@"; }
  prepare()   { :; }
else
  echo "target: local database '$DB_NAME' (will be DROPPED and recreated)"
  psql_run() { sudo -n -u postgres psql "$@"; }
  prepare()  { sudo -n -u postgres psql -q -c "drop database if exists $DB_NAME" -c "create database $DB_NAME"; }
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
