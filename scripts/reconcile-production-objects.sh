#!/usr/bin/env bash
# =============================================================================
# reconcile-production-objects.sh
# =============================================================================
# Compares the schema objects that matter for convergence between two databases:
# the release candidate chain and production.
#
# WHY THIS EXISTS
# The candidate and production diverged materially. An earlier probe recorded
# "70 production-only functions"; a full comparison finds 72 production-only
# function names and 47 production-only triggers. The number matters less than
# which of them are load-bearing, so this script answers the questions that
# decide whether a migration is safe rather than just counting objects:
#
#   1. Which production functions are absent from the candidate?
#   2. Which production triggers are absent from the candidate, and what do they
#      run? A trigger that fires on a business- or invoice-table write is a
#      behavioural divergence, not just a missing object.
#   3. Which functions the application actually calls are missing from either
#      side? A missing RPC is a user-visible break; a missing unused helper is
#      not.
#   4. Which unique indexes backing ON CONFLICT targets exist on one side only?
#      A missing arbiter makes a settlement insert abort at parse time.
#
# READ-ONLY. Every query is a catalog read. Point it at production safely.
#
# USAGE
#   CANDIDATE_URL=postgresql://... PRODUCTION_URL=postgresql://... \
#     scripts/reconcile-production-objects.sh > report.md
#
# For production, prefer a read-only role. The script also sets
# default_transaction_read_only as a second guard.
# =============================================================================

set -uo pipefail

CANDIDATE_URL="${CANDIDATE_URL:-}"
PRODUCTION_URL="${PRODUCTION_URL:-${SUPABASE_DB_URL:-}}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ -z "$CANDIDATE_URL" ] || [ -z "$PRODUCTION_URL" ]; then
  echo "usage: CANDIDATE_URL=... PRODUCTION_URL=... $0 > report.md" >&2
  echo "  (PRODUCTION_URL defaults to \$SUPABASE_DB_URL)" >&2
  exit 2
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# --- read-only guards -------------------------------------------------------
# PRODUCTION_URL gets an explicit read-only transaction as a second line of
# defence behind whatever role is supplied.
q_candidate()  { psql "$CANDIDATE_URL"  -tA -F'|' -c "$1"; }
q_production() { PGOPTIONS='-c default_transaction_read_only=on' \
                   psql "$PRODUCTION_URL" -tA -F'|' -c "$1"; }

FUNCS_SQL="
  select p.proname||'('||pg_get_function_arguments(p.oid)||')'
  from pg_proc p
  where p.pronamespace = 'public'::regnamespace
  order by 1"

TABLES_SQL="
  select c.relname
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r'
  order by 1"

TRIGGERS_SQL="
  select t.tgname||' ON '||c.relname||' -> '||p.proname
  from pg_trigger t
  join pg_class c on c.oid = t.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  join pg_proc p on p.oid = t.tgfoid
  where n.nspname = 'public' and not t.tgisinternal
  order by 1"

# Unique indexes are compared by shape, not by name: the same index is often
# created under different names on each side, and reporting that as divergence
# would bury the real differences. Shape is table + columns + predicate.
UNIQUE_IDX_SQL="
  select c.relname
         ||' ('||coalesce((
             select string_agg(a.attname, ',' order by k.ord)
             from unnest(i.indkey) with ordinality as k(attnum, ord)
             join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k.attnum
           ), '')||')'
         ||coalesce(' WHERE '||pg_get_expr(i.indpred, i.indrelid), '')
  from pg_index i
  join pg_class c on c.oid = i.indrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and i.indisunique and c.relkind = 'r'
  order by 1"

echo "  gathering candidate objects..."
q_candidate "$FUNCS_SQL"     | sort > "$TMP/cand_fn.txt"
q_candidate "$TRIGGERS_SQL"  | sort > "$TMP/cand_trig.txt"
q_candidate "$UNIQUE_IDX_SQL"| sort > "$TMP/cand_idx.txt"
q_candidate "$TABLES_SQL"     | sort > "$TMP/cand_tbl.txt"

echo "  gathering production objects..." >&2
q_production "$FUNCS_SQL"     | sort > "$TMP/prod_fn.txt"
q_production "$TRIGGERS_SQL"  | sort > "$TMP/prod_trig.txt"
q_production "$UNIQUE_IDX_SQL"| sort > "$TMP/prod_idx.txt"
q_production "$TABLES_SQL"     | sort > "$TMP/prod_tbl.txt"

# Indexes are only comparable for tables that exist on both sides. An index on a
# table the other side has not created yet is expected, not drift.
comm -12 "$TMP/cand_tbl.txt" "$TMP/prod_tbl.txt" > "$TMP/shared_tbl.txt"

sed 's/(.*//' "$TMP/cand_fn.txt" | sort -u > "$TMP/cand_names.txt"
sed 's/(.*//' "$TMP/prod_fn.txt" | sort -u > "$TMP/prod_names.txt"

# RPCs the application and Edge Functions call.
if [ -d "$REPO_ROOT/src" ]; then
  grep -rhoE "\.rpc\(\s*['\"][a-z0-9_]+['\"]" \
    "$REPO_ROOT/src" "$REPO_ROOT/supabase/functions" 2>/dev/null \
    | grep -oE "['\"][a-z0-9_]+['\"]" | tr -d "\"'" | sort -u > "$TMP/rpc_called.txt"
else
  : > "$TMP/rpc_called.txt"
fi

echo
echo "# Production reconciliation report"
echo
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo
echo "Read-only. Candidate and production are compared by catalog inspection;"
echo "neither database is modified."
echo
echo "## Object counts"
echo
echo "| Object | Candidate | Production |"
echo "|---|---|---|"
printf '| Functions | %s | %s |\n' "$(wc -l < "$TMP/cand_fn.txt" | tr -d ' ')" "$(wc -l < "$TMP/prod_fn.txt" | tr -d ' ')"
printf '| Distinct function names | %s | %s |\n' "$(wc -l < "$TMP/cand_names.txt" | tr -d ' ')" "$(wc -l < "$TMP/prod_names.txt" | tr -d ' ')"
printf '| Triggers | %s | %s |\n' "$(wc -l < "$TMP/cand_trig.txt" | tr -d ' ')" "$(wc -l < "$TMP/prod_trig.txt" | tr -d ' ')"
printf '| Unique indexes | %s | %s |\n' "$(wc -l < "$TMP/cand_idx.txt" | tr -d ' ')" "$(wc -l < "$TMP/prod_idx.txt" | tr -d ' ')"
echo

echo "## 1. Functions in production but not in the candidate"
echo
echo "Absent objects are not automatically defects — most are superseded or"
echo "belong to features outside this release. They are listed so the decision to"
echo "leave them is deliberate. The load-bearing ones are identified in section 4."
echo
comm -13 "$TMP/cand_names.txt" "$TMP/prod_names.txt" | sed 's/^/- `/; s/$/`/'
echo

echo "## 2. Triggers in production but not in the candidate"
echo
echo "A missing trigger is a behavioural divergence: production performs work on"
echo "write that the candidate will not. Check each table before converging."
echo
comm -23 "$TMP/prod_trig.txt" "$TMP/cand_trig.txt" | sed 's/^/- `/; s/$/`/'
echo

echo "## 3. Triggers in the candidate but not in production"
echo
comm -13 "$TMP/prod_trig.txt" "$TMP/cand_trig.txt" | sed 's/^/- `/; s/$/`/'
echo

echo "## 4. Application RPC calls that do not resolve"
echo
echo "These are user-visible: the code calls an RPC the database cannot find."
echo
missing_prod="$(comm -23 "$TMP/rpc_called.txt" "$TMP/prod_names.txt")"
missing_cand="$(comm -23 "$TMP/rpc_called.txt" "$TMP/cand_names.txt")"
if [ -n "$missing_cand" ]; then
  echo "### Called by the app, missing from the CANDIDATE (must be zero)"
  echo
  echo "$missing_cand" | sed 's/^/- `/; s/$/`/'
else
  echo "### Called by the app, missing from the CANDIDATE: none"
fi
echo
if [ -n "$missing_prod" ]; then
  echo "### Called by the app, missing from PRODUCTION"
  echo
  echo "Expected: these are new capabilities in this release. Confirm each is"
  echo "included in the migration package before deployment."
  echo
  echo "$missing_prod" | sed 's/^/- `/; s/$/`/'
else
  echo "### Called by the app, missing from PRODUCTION: none"
fi
echo

echo "## 5. Unique indexes present on one side only"
echo
echo "These matter beyond performance. An \`ON CONFLICT\` target with no matching"
echo "unique index is a statement parse error, so a settlement or idempotent write"
echo "aborts on the first attempt and cannot be worked around by retrying."
echo
echo "Compared by shape (table, columns, predicate), not by index name, because"
echo "the same index is frequently created under different names on each side."
echo
echo "Restricted to tables that exist on both sides. An index on a table the other"
echo "side has not created is expected, and is covered by the table diff instead."
echo
# keep only lines whose table (the token before the first space) is shared
filter_shared() {
  awk -v shared="$TMP/shared_tbl.txt" '
    BEGIN { while ((getline t < shared) > 0) ok[t] = 1 }
    { tbl = $0; sub(/ .*/, "", tbl); if (tbl in ok) print }
  '
}
echo "### Present in the candidate, absent from production"
echo
comm -13 "$TMP/prod_idx.txt" "$TMP/cand_idx.txt" | filter_shared | sed 's/^/- `/; s/$/`/'
echo
echo "### Present in production, absent from the candidate"
echo
comm -23 "$TMP/prod_idx.txt" "$TMP/cand_idx.txt" | filter_shared | sed 's/^/- `/; s/$/`/'
echo

echo "## 6. What this report does not decide"
echo
echo "It reports divergence, not intent. A production-only function may be dead"
echo "code, a superseded earlier implementation, or the only working"
echo "implementation of a live feature; the catalog cannot distinguish these."
echo "Each entry in sections 1, 2 and 5 needs a deliberate disposition in the"
echo "migration package before production convergence is approved."
