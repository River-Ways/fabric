#!/usr/bin/env bash
# Migration-safety rehearsal: database-free checks.
# Every step records the exact command and its exit code. A check that cannot
# run is recorded as BLOCKED, never as a pass.
set -u
cd "$(dirname "$0")/.."
mkdir -p .artifacts/logs

rc_report=.artifacts/logs/exit_codes.tsv
: > "$rc_report"

run_step() { # run_step <id> <logfile> <command...>
  local id="$1" log="$2"; shift 2
  printf '\n===== %s :: %s\n' "$id" "$*" > "$log"
  ( "$@" ) >> "$log" 2>&1
  local rc=$?
  printf '===== %s exit=%s\n' "$id" "$rc" >> "$log"
  printf '%s\t%s\t%s\n' "$id" "$rc" "$*" >> "$rc_report"
  printf '%-28s exit=%s  -> %s\n' "$id" "$rc" "$log"
  return 0
}

echo "### environment probe (see .artifacts/logs/environment.log)"
{
  echo "run_started_epoch: $(date +%s)"
  echo "date_utc: $(date -u)"
  echo "candidate_sha: ${CANDIDATE_SHA:-$(git rev-parse HEAD)}"
  echo "evidence_branch_tip: $(git rev-parse HEAD)"
  echo "--- psql ---"; command -v psql || echo "ABSENT"
  echo "--- pg_isready ---"; command -v pg_isready || echo "ABSENT"
  echo "--- postgres ---"; command -v postgres || echo "ABSENT"
  echo "--- docker cli ---"; command -v docker || echo "ABSENT"
  echo "--- docker daemon ---"; timeout 15 docker info --format '{{.ServerVersion}}' 2>&1 || true
  echo "--- production credential ---"
  echo "SUPABASE_DB_URL not read and not used (safety boundary)"
  echo "--- versions ---"
  python3 --version; bash --version | head -1; git --version
  node --version 2>/dev/null || echo "node absent"
  jq --version 2>/dev/null || echo "jq absent"
} > .artifacts/logs/environment.log 2>&1
cat .artifacts/logs/environment.log

run_step guards          .artifacts/logs/guards.log                 bash scripts/test_convergence_guards.sh
run_step scope_validate  .artifacts/logs/validate_convergence_plan.log python3 scripts/validate_convergence_plan.py
run_step chain_apply     .artifacts/logs/check_migration_apply.log  python3 scripts/check_migration_apply.py
run_step shadowed_tables .artifacts/logs/shadowed_tables.log        python3 scripts/check_shadowed_table_definitions.py
run_step repair_coverage .artifacts/logs/shadowed_repair_coverage.log python3 scripts/check_shadowed_repair_coverage.py
run_step schema_drift    .artifacts/logs/schema_drift.log           python3 scripts/check_schema_drift.py

echo
echo "### exit code table (.artifacts/logs/exit_codes.tsv)"
cat "$rc_report"
