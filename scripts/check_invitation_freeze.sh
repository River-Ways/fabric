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

EXPECTED="0e747f650d481fe860a4a9af28d5bf676a07181c"
FROZEN="${EXPECTED}"
TARGET="${1:-HEAD}"

# The frozen reference must resolve to EXACTLY the expected commit. Checking only
# that *a* commit exists at a ref would accept a typo, an abbreviation resolving
# elsewhere, or a deliberately substituted SHA.
RESOLVED="$(git rev-parse --verify "${FROZEN}^{commit}" 2>/dev/null)" || {
  echo "FATAL: frozen commit ${FROZEN} is not present in this clone."
  echo "       A shallow clone cannot verify the freeze. Run: git fetch --unshallow"
  exit 2
}

if [ "${RESOLVED}" != "${EXPECTED}" ]; then
  echo "FATAL: frozen reference resolves to ${RESOLVED}"
  echo "       expected                          ${EXPECTED}"
  echo "       The freeze constant has been altered or is ambiguous."
  exit 3
fi

if [ "${#RESOLVED}" -ne 40 ]; then
  echo "FATAL: frozen reference is not a full 40-character SHA: ${RESOLVED}"
  exit 3
fi

# Independent anchor. Comparing the commit constant to itself proves nothing: a
# single edited constant moves both sides and the check still agrees. The tree
# hash is content-addressed over every file in the frozen commit, so pointing the
# constant at a different commit -- or at a later commit that modified a frozen
# file -- changes the tree and is caught here.
EXPECTED_TREE="b5c5d41f9d77c7b9579b7908efb2cd036986c16b"
RESOLVED_TREE="$(git rev-parse --verify "${FROZEN}^{tree}" 2>/dev/null)"
if [ "${RESOLVED_TREE}" != "${EXPECTED_TREE}" ]; then
  echo "FATAL: frozen commit tree does not match the pinned tree."
  echo "       resolved ${RESOLVED_TREE}"
  echo "       pinned   ${EXPECTED_TREE}"
  echo "       The frozen reference does not point at the commit that was reviewed."
  exit 3
fi

if ! git merge-base --is-ancestor "${FROZEN}" "${TARGET}" 2>/dev/null; then
  echo "FATAL: frozen commit ${FROZEN} is not an ancestor of ${TARGET}."
  echo "       Comparing unrelated histories proves nothing."
  exit 3
fi

echo "Frozen target: ${RESOLVED}"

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
#   1. frozen commit vs the WORKING TREE -- `git diff <commit>` compares the
#      commit against the index AND the working tree, so STAGED and UNSTAGED
#      edits are both caught. A commit-to-commit diff silently ignores both.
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
