#!/usr/bin/env bash
# run_db_suites.sh — run every database suite with real per-suite isolation.
#
# Why this exists: the suites were previously executed as a hardcoded list, and
# two problems followed from that.
#
#  1. Coverage drifted. GitHub CI ran 25 of 61 suites; five of the omitted ones
#     were confidentiality/authorization tests, so a regression in them could
#     not fail CI. A hardcoded list cannot notice a new suite.
#
#  2. Suites leak state into each other. 10-13 pass alone and fail after a long
#     sequential run because they mutate data directly and several run
#     `SET ROLE`/`set_user` without resetting. Running every file in one session
#     therefore reports failures that are artifacts of ordering.
#
# Each suite gets its own database cloned from a template built once. Cloning is
# a file copy, so isolation costs ~0.5s per suite.
#
# Usage:
#   bash scripts/run_db_suites.sh                 # run everything
#   bash scripts/run_db_suites.sh --exclude-legacy # skip the known-stale set
#   bash scripts/run_db_suites.sh 39 43           # run specific suites by prefix
set -u
cd "$(dirname "$0")/.."

PSQL="${PSQL:-psql}"
TEMPLATE="${TEMPLATE:-avz_suite_template}"
KEEP_TEMPLATE="${KEEP_TEMPLATE:-0}"
EXCLUDE_LEGACY=0
SELECT=()
EXCLUDE=()

while [ $# -gt 0 ]; do
  case "$1" in
    --exclude-legacy) EXCLUDE_LEGACY=1 ;;
    --exclude) shift; EXCLUDE+=("${1:-}") ;;
    *) SELECT+=("$1") ;;
  esac
  shift
done

is_excluded() {
  local s="$1"
  for e in "${EXCLUDE[@]}"; do [ -n "$e" ] && [ "$s" = "$e" ] && return 0; done
  return 1
}

# Suites that cannot pass against the current schema. Each was verified to fail
# identically on base 889a8808 and on HEAD, so none is a branch-introduced
# regression; they are stale artifacts targeting an older schema generation.
# See RELEASE_MANIFEST.md §4.5 for the per-suite error evidence.
LEGACY_STALE=(
  01_rls_policies
  02_financial_functions
  03_integration_tests
  07_global_money_tax_currency
  14_operational_business_graph_e2e
  36_platform_activity_emitter_security
  44_ads_payment_reference_proof
)

is_legacy() {
  local s="$1"
  for l in "${LEGACY_STALE[@]}"; do [ "$s" = "$l" ] && return 0; done
  return 1
}

# Suites that need seed data the migrations do not provide. Applied to the
# suite's own clone, so the fixture cannot leak into any other suite.
fixture_for() {
  case "$1" in
    05_global_business_structure_integrity) echo "tests/database/fixtures/00_two_organization_seed.sql" ;;
    *) echo "" ;;
  esac
}

echo "== building template database $TEMPLATE =="
if [ "${REUSE_TEMPLATE:-0}" = "1" ] && "$PSQL" -d "$TEMPLATE" -tAc "select 1" >/dev/null 2>&1; then
  echo "reusing existing template (REUSE_TEMPLATE=1)"
else
  dropdb --if-exists "$TEMPLATE" 2>/dev/null
  createdb "$TEMPLATE" || exit 2
  "$PSQL" -q -d "$TEMPLATE" -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql >/dev/null || {
    echo "FAIL: ci_shim could not be applied"; exit 2; }
  for f in $(ls supabase/migrations/*.sql | sort); do
    "$PSQL" -q -d "$TEMPLATE" -v ON_ERROR_STOP=1 -f "$f" >/dev/null 2>&1 || {
      echo "FAIL: migration did not apply: $f"; exit 2; }
  done
  # pgtap is required by the legacy suites 01-03; installing it here means the
  # template matches what those suites expect rather than being silently thinner.
  "$PSQL" -q -d "$TEMPLATE" -c "CREATE EXTENSION IF NOT EXISTS pgtap;" >/dev/null 2>&1
  echo "template ready ($(ls supabase/migrations/*.sql | wc -l) migrations)"
fi

PASS=0; FAIL=0; SKIP=0
FAILED=()

run_suite() {
  local spec="$1" db="avz_run_$$"
  dropdb --if-exists "$db" 2>/dev/null
  createdb -T "$TEMPLATE" "$db" || { echo "FAIL  $spec (clone)"; FAIL=$((FAIL+1)); FAILED+=("$spec"); return; }
  local fix; fix=$(fixture_for "$spec")
  if [ -n "$fix" ]; then
    if ! "$PSQL" -q -d "$db" -v ON_ERROR_STOP=1 -f "$fix" >/dev/null 2>&1; then
      echo "FAIL  $spec (fixture $fix did not apply)"
      FAIL=$((FAIL+1)); FAILED+=("$spec"); dropdb --if-exists "$db" 2>/dev/null; return
    fi
  fi
  local out rc
  out=$("$PSQL" -q -d "$db" -v ON_ERROR_STOP=1 -f "tests/database/$spec.sql" 2>&1); rc=$?
  dropdb --if-exists "$db" 2>/dev/null
  if [ "$rc" -eq 0 ]; then
    printf 'ok    %s\n' "$spec"; PASS=$((PASS+1))
  else
    # A traceback/segfault is not a test failure; distinguish it so a crashed
    # runner is never counted as a passing assertion.
    local reason
    reason=$(printf '%s' "$out" | grep -E "ERROR|FATAL" | head -1 | cut -c1-110)
    printf 'FAIL  %s | %s\n' "$spec" "${reason:-exit $rc}"
    FAIL=$((FAIL+1)); FAILED+=("$spec")
  fi
}

if [ ${#SELECT[@]} -gt 0 ]; then
  specs=()
  for pat in "${SELECT[@]}"; do
    for f in tests/database/*.sql; do
      b=$(basename "$f" .sql)
      case "$b" in "$pat"_*|"$pat") specs+=("$b") ;; esac
    done
  done
else
  specs=()
  for f in tests/database/*.sql; do
    b=$(basename "$f" .sql)
    [ "$b" = "ci_shim" ] && continue
    specs+=("$b")
  done
fi

for spec in "${specs[@]}"; do
  if [ "$EXCLUDE_LEGACY" -eq 1 ] && is_legacy "$spec"; then
    printf 'skip  %s (known stale — see manifest §4.5)\n' "$spec"; SKIP=$((SKIP+1)); continue
  fi
  if is_excluded "$spec"; then
    printf 'skip  %s (excluded by request)\n' "$spec"; SKIP=$((SKIP+1)); continue
  fi
  run_suite "$spec"
done

[ "$KEEP_TEMPLATE" = "1" ] || dropdb --if-exists "$TEMPLATE" 2>/dev/null

echo
echo "suites: $PASS passed | $FAIL failed | $SKIP skipped"
if [ "$FAIL" -ne 0 ]; then
  echo "failed:"
  for s in "${FAILED[@]}"; do echo "  - $s"; done
  exit 1
fi
