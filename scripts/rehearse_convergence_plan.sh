#!/usr/bin/env bash
# rehearse_convergence_plan.sh -- apply the generated convergence plan to a
# fresh restore of the production-derived baseline, reproducibly.
#
# The plan has a genuine circular dependency: some tables reference functions
# (CHECK constraints, defaults, policies) while some SQL-language functions
# reference tables. plpgsql bodies are late-bound and do not care, but SQL
# bodies are validated at CREATE time. A single ordered pass therefore cannot
# work; this runner applies the stages repeatedly until a pass makes no further
# progress, then reports whatever is left. Any residual failure is a real
# finding, not an artifact of ordering.
#
# Usage: rehearse_convergence_plan.sh [target-db]
set -uo pipefail
cd "$(dirname "$0")/.."

TARGET="${1:-avenize_rehearse}"
DUMP="${DUMP:-.artifacts/convergence-recovery/prod_schema.sql}"
PLAN=".artifacts/convergence-recovery/plan"
DB="postgresql://postgres@127.0.0.1:5442/$TARGET"
STAGES=(00_prereq_extensions 01_add_columns 02_add_tables 03_add_functions)

echo "== restoring fresh baseline into $TARGET =="
bash scripts/build_prod_baseline.sh "$DUMP" "$TARGET" >/dev/null 2>&1 || {
  echo "BASELINE FAILED"; exit 2; }

# Fingerprint the schema so 'progress' means a real change, not a repeated attempt.
fingerprint() {
  psql "$DB" -tA -c "
    SELECT md5(string_agg(x, '|' ORDER BY x)) FROM (
      SELECT 'col:'||table_name||'.'||column_name AS x FROM information_schema.columns WHERE table_schema='public'
      UNION ALL SELECT 'rel:'||relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='public' AND c.relkind IN ('r','v','m','p')
      UNION ALL SELECT 'fn:'||p.oid::text||':'||p.proname FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
        WHERE n.nspname='public') s;"
}

echo "== applying plan (multi-pass) =="
prev="$(fingerprint)"; pass=0
while :; do
  pass=$((pass+1))
  errs=0
  for st in "${STAGES[@]}"; do
    # No ON_ERROR_STOP: a stage is expected to fail early while its
    # dependencies are still missing. Errors are counted, not fatal, until a
    # pass stops making progress.
    n=$(psql "$DB" -q -f "$PLAN/$st.sql" 2>&1 | grep -c "^psql:.*ERROR" || true)
    errs=$((errs+n))
  done
  now="$(fingerprint)"
  echo "  pass $pass: errors=$errs"
  if [ "$now" = "$prev" ]; then break; fi
  prev="$now"
  if [ "$pass" -ge 8 ]; then echo "  (stopping after 8 passes)"; break; fi
done

echo "== residual failures after convergence =="
final=0
for st in "${STAGES[@]}"; do
  out=$(psql "$DB" -q -v ON_ERROR_STOP=1 -f "$PLAN/$st.sql" 2>&1)
  n=$(echo "$out" | grep -c "ERROR" || true)
  printf '  %-22s residual errors: %s\n' "$st" "$n"
  if [ "$n" -gt 0 ]; then echo "$out" | grep "ERROR" | sed 's/^/      /' | sort -u | head -6; fi
  final=$((final+n))
done

if [ "$final" -eq 0 ]; then echo "REHEARSAL OK -- plan applies cleanly"; exit 0; fi
echo "REHEARSAL INCOMPLETE -- $final residual error(s) above"; exit 1
