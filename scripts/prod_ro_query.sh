#!/usr/bin/env bash
# Read-only production query helper.
#
# Every statement is wrapped in BEGIN READ ONLY / ROLLBACK, which PostgreSQL
# enforces server-side: a write inside it raises "cannot execute ... in a
# read-only transaction". PGOPTIONS is NOT used as the guard because the
# Supabase pooler drops it (verified 2026-10-22 — a CREATE TABLE through the
# pooler with default_transaction_read_only=on still succeeded).
#
# Usage: scripts/prod_ro_query.sh "SELECT 1;"   (or SQL on stdin)
set -euo pipefail
: "${SUPABASE_DB_URL:?SUPABASE_DB_URL must be set}"

sql="${1:-$(cat)}"
# Reject anything that looks like an intended mutation before we even connect.
if grep -Eqi '^[[:space:]]*(insert|update|delete|drop|create|alter|truncate|grant|revoke|comment|copy|vacuum|reindex|call|do)[[:space:]]' <<<"$sql"; then
  echo "REFUSED: statement looks like a mutation; this helper is read-only." >&2
  exit 2
fi

psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -X -q -P pager=off -c "BEGIN READ ONLY;" -c "$sql" -c "ROLLBACK;"
