#!/usr/bin/env bash
# Freeze guard for the invitation review (PR #959).
#
# Fails if any frozen artifact changed after the frozen commit. A review that
# validates a moving target is worthless, so this must exit non-zero the moment
# a migration, a database test, or the touched application source moves.
#
# Usage: scripts/check_invitation_freeze.sh [<ref-to-compare>]
#   default ref is HEAD
#
# Exit codes: 0 intact, 1 changed, 2 cannot determine (e.g. shallow clone).
set -uo pipefail

FROZEN="0e747f650d481fe860a4a9af28d5bf676a07181c"
TARGET="${1:-HEAD}"

if ! git cat-file -e "${FROZEN}^{commit}" 2>/dev/null; then
  echo "FATAL: frozen commit ${FROZEN} is not present in this clone."
  echo "       A shallow clone cannot verify the freeze. Run: git fetch --unshallow"
  exit 2
fi

PATHS=(
  'supabase/migrations/20261217130000*'
  'supabase/migrations/20261217140000*'
  'tests/database/65*'
  'tests/database/66*'
  'tests/database/67*'
  'tests/database/68*'
  'tests/database/69*'
  'tests/database/70*'
  'src/lib/businessOS.ts'
  'src/pages/Tasks.tsx'
  'scripts/verify-local-ci.sh'
)

# Two comparisons, because either alone is insufficient:
#   1. frozen commit vs the WORKING TREE -- catches uncommitted and staged edits,
#      which a commit-to-commit diff silently ignores.
#   2. frozen commit vs an explicit ref, when one is supplied.
status=0

if ! git diff --quiet "${FROZEN}" -- "${PATHS[@]}"; then
  echo "FROZEN ARTIFACTS CHANGED IN THE WORKING TREE (vs ${FROZEN})"
  echo "Uncommitted or staged edits exist. A reviewer would be reading different"
  echo "files than the ones that were verified."
  git --no-pager diff --stat "${FROZEN}" -- "${PATHS[@]}"
  status=1
fi

if [ "$TARGET" != "HEAD" ] && ! git diff --quiet "${FROZEN}..${TARGET}" -- "${PATHS[@]}"; then
  echo "FROZEN ARTIFACTS CHANGED: ${FROZEN}..${TARGET}"
  git --no-pager diff --stat "${FROZEN}..${TARGET}" -- "${PATHS[@]}"
  status=1
fi

if [ "$status" -eq 0 ]; then
  echo "FROZEN ARTIFACTS INTACT: ${FROZEN} (working tree clean for all frozen paths)"
  exit 0
fi

echo
echo "The review target has moved. Restart the review against the new commit."
exit 1
