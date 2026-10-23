#!/usr/bin/env bash
# RETIRED: this legacy runner is intentionally fail-closed.
#
# The previous implementation replayed every historical migration against a
# hand-managed production database, ran each file in autocommit mode, retried
# failures after partial commits, and could exit 0 even when migrations failed
# or the migration directory was missing.
#
# Do not restore the old behavior. Use the reviewed, pinned convergence path:
#   1. Complete and verify the independent backup/restore gate.
#   2. Regenerate the plan from fresh live read-only evidence.
#   3. Review and approve the exact migration set and hashes.
#   4. Use scripts/validate_convergence_plan.py and
#      scripts/apply_convergence_plan.sh only under the explicit production
#      change authorization process.
#
# This script must never perform production writes.

set -u
echo "ERROR: scripts/apply_migrations_live.sh is retired and will not apply migrations." >&2
echo "Use the reviewed convergence-plan workflow after backup verification and explicit production authorization." >&2
exit 2
