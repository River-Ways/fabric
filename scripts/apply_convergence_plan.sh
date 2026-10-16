#!/usr/bin/env bash
# apply_convergence_plan.sh — apply ONLY the reviewed, bounded convergence set
# to the LIVE Supabase database.
#
# This replaces the blind full-chain replay in apply_migrations_live.sh for the
# production convergence change. It applies exactly the migrations named in
# `supabase/contract/convergence_plan.json` -> reviewed_apply_set, in order, and
# stops on the first unexpected failure.
#
# Safety properties (fail-closed):
#   1. Refuses to run unless a restorable backup has been acknowledged:
#      set BACKUP_CONFIRMED=yes after taking a Supabase snapshot / pg_dump.
#   2. Refuses to run without SUPABASE_DB_URL. The value is never echoed.
#   3. --dry-run lists the exact set and touches nothing.
#   4. ON_ERROR_STOP=1 per file; the loop halts on the first failure rather
#      than continuing or silently retrying.
#   5. Writes an append-only ledger with the git HEAD it ran at, so the applied
#      set is provable after the fact.
#
# Usage:
#   # 1. take a backup first (Supabase Dashboard -> Database -> Backups, or:)
#   #    pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
#   # 2. rehearse if desired
#   scripts/apply_convergence_plan.sh --dry-run
#   # 3. apply
#   SUPABASE_DB_URL=... BACKUP_CONFIRMED=yes scripts/apply_convergence_plan.sh
#   # 4. verify
#   scripts/verify_live_db.sh
#   APP_URL=https://app.avenize.com scripts/verify-production.sh
#
# Requires: psql, python3, jq (or python3 alone for JSON).

set -u
cd "$(dirname "$0")/.."

PLAN="supabase/contract/convergence_plan.json"
LEDGER="supabase/convergence_apply_ledger.txt"
DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

if [ ! -f "$PLAN" ]; then
  echo "ERROR: $PLAN not found. Run: python3 scripts/plan_migration_convergence.py" >&2
  exit 2
fi

# The reviewed set, in order, straight from the plan.
mapfile -t SET < <(python3 -c "
import json,sys
p=json.load(open('$PLAN'))
for m in p['reviewed_apply_set']:
    print(m)
")
if [ "${#SET[@]}" -eq 0 ]; then
  echo "Nothing to apply: the reviewed set is empty (contract already converged?)." 
  exit 0
fi

echo "Reviewed convergence set (${#SET[@]} migrations):"
for m in "${SET[@]}"; do echo "  $m"; done

if [ "$DRY_RUN" = "1" ]; then
  echo
  echo "DRY RUN — nothing applied."
  exit 0
fi

# ---- guard rails ------------------------------------------------------------

if [ -z "${SUPABASE_DB_URL:-}" ]; then
  echo "ERROR: set SUPABASE_DB_URL (never echo it into logs or chat)." >&2
  exit 2
fi

if [ "${BACKUP_CONFIRMED:-}" != "yes" ]; then
  cat >&2 <<'EOF'
ERROR: refusing to apply without a confirmed restorable backup.

Take one first, then re-run with BACKUP_CONFIRMED=yes:
  pg_dump "$SUPABASE_DB_URL" -Fc -f avenize-pre-convergence.dump
  # or Supabase Dashboard -> Project Settings -> Database -> Backups -> Create

This guard exists because a migration that succeeds on a fresh database can
still conflict with hand-managed production objects or data.
EOF
  exit 3
fi

# ---- preflight: every named file must exist ---------------------------------

for m in "${SET[@]}"; do
  if [ ! -f "supabase/migrations/$m" ]; then
    echo "ERROR: reviewed set names a migration that is not in the tree: $m" >&2
    exit 4
  fi
done

# ---- apply, stop on first failure ------------------------------------------

HEAD=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
{
  echo "# convergence apply ledger"
  echo "# git HEAD: $HEAD"
  echo "# started: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} >> "$LEDGER"

applied=0
for m in "${SET[@]}"; do
  out=$(mktemp)
  if psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -q -f "supabase/migrations/$m" >"$out" 2>&1; then
    echo "OK   $m"
    echo "APPLIED $m" >> "$LEDGER"
    applied=$((applied+1))
  else
    echo "FAIL $m" >&2
    tail -8 "$out" >&2
    echo "FAILED  $m  (halted after $applied applied)" >> "$LEDGER"
    echo "" >> "$LEDGER"
    echo "HALTED on first failure after $applied/${#SET[@]} migrations." >&2
    echo "Do NOT continue blindly. Inspect the error above, then either patch the" >&2
    echo "migration or record the item as BLOCKED with cause." >&2
    rm -f "$out"
    exit 5
  fi
  rm -f "$out"
done

echo "" >> "$LEDGER"
echo "COMPLETED $applied/${#SET[@]} at git $HEAD" >> "$LEDGER"
echo "" >> "$LEDGER"

echo
echo "Applied $applied/${#SET[@]} migrations. Ledger: $LEDGER"
echo "Next: scripts/verify_live_db.sh && APP_URL=https://app.avenize.com scripts/verify-production.sh"
