#!/usr/bin/env bash
# apply_migrations_live.sh — RETIRED. Refuses to run.
#
# This script previously blind-replayed every file matching
# supabase/migrations/*.sql against the live database. It had four defects,
# each of which alone is disqualifying for production use:
#
#   1. SELECTION — applied the whole directory glob, never a reviewed set. An
#      unapproved or half-written migration would be applied.
#   2. ATOMICITY — ran each file with plain `psql -f`, so a file that failed
#      midway left its earlier statements COMMITTED. Demonstrated on
#      PostgreSQL 17.11: a file failing on statement 2 had already committed
#      statement 1.
#   3. RETRY — ran a second pass over failures, which for a non-atomic runner
#      re-runs statements that already landed and reports the resulting
#      "already exists" error as if it were the original failure.
#   4. EXIT STATUS — ended on `grep "^FAIL" ... || echo "no failures"`. grep
#      exits 1 on no-match and 0 on match, so the chained echo always
#      succeeded: the script exited 0 whether every migration applied or every
#      migration failed. Automation read success from total failure.
#
# The approved path is scripts/apply_convergence_plan.sh, which validates a
# sha256-pinned reviewed set, applies each file under --single-transaction,
# halts on first failure, distinguishes a rolled-back SQL error from an
# indeterminate connection loss, and exits nonzero on failure.
#
# Historical fixture use is preserved via --fixture-mode, which requires an
# explicit target that is provably NOT production.

set -uo pipefail

if [ "${1:-}" = "--fixture-mode" ]; then
  shift
  exec "$(dirname "$0")/apply_migrations_fixture.sh" "$@"
fi

cat >&2 <<'MSG'
==========================================================================
apply_migrations_live.sh is RETIRED and will not run.

It had four defects that make it unsafe for production:
  1. applied the whole migrations glob, not a reviewed set
  2. non-atomic per-file execution (partial files committed on failure)
  3. a retry pass over partially-applied files
  4. exit status 0 even when every migration failed

Use the approved convergence path instead:

  python3 scripts/plan_migration_convergence.py      # build the reviewed set
  python3 scripts/validate_convergence_plan.py       # validate + sha256 check
  scripts/apply_convergence_plan.sh                  # apply, fail-closed

Read docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md first.

For non-production fixture work only:
  scripts/apply_migrations_live.sh --fixture-mode --target <isolated-db>
==========================================================================
MSG

# Fail closed. Nothing is applied.
exit 64
