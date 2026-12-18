#!/usr/bin/env bash
# hermetic_env.sh — enforce offline hermeticity for test suites.
#
# A suite that builds a local fixture must not be able to reach a live project.
# There are two distinct failure modes, and closing only one is not enough:
#
#   1. A variable the code under test consults is left set. `verify-production.sh`
#      and `verify_production_contract.py` resolve their target as
#      `SUPABASE_URL` *or* `VITE_SUPABASE_URL`, so scrubbing only the plain name
#      silently leaves the suite pointed at the real project. Every spelling must
#      be neutralized.
#   2. A live URL survives anyway (a wrapper, a sourced .env, a new variable
#      name). The suite must FAIL CLOSED rather than quietly probe production.
#
# Usage:
#     source scripts/lib/hermetic_env.sh
#     assert_hermetic || exit 1        # refuse to start if a live target is set
#     "${SCRUB[@]}" SUPABASE_URL=http://127.0.0.1:$PORT ...   # per-case fixture
#
# `assert_hermetic` is deliberately an explicit call rather than something that
# runs on source: a suite that forgets to call it should be visible in review,
# and a suite that calls it gets a hard stop.

# Every environment name that can point a verifier at a Supabase project.
SUPABASE_ENV_NAMES=(
  SUPABASE_URL
  SUPABASE_KEY
  SUPABASE_ANON_KEY
  SUPABASE_SERVICE_ROLE_KEY
  VITE_SUPABASE_URL
  VITE_SUPABASE_ANON_KEY
)

# `env -u <name>` for every spelling, for use as a command prefix:
#     "${SCRUB[@]}" SUPABASE_URL=http://127.0.0.1:$PORT bash scripts/verify-production.sh
SCRUB=(env)
for _n in "${SUPABASE_ENV_NAMES[@]}"; do
  SCRUB+=(-u "$_n")
done
unset _n

# True when a URL string is loopback (or empty). Anything else is a live host.
_is_loopback() {
  case "${1:-}" in
    "") return 0 ;;
    http://127.0.0.1:*|http://127.0.0.1|http://localhost:*|http://localhost) return 0 ;;
    "http://[::1]:"*|"http://[::1]") return 0 ;;
    *) return 1 ;;
  esac
}

# Names that determine REACHABILITY. A key alone cannot contact anything; a URL
# can. So the fail-closed check is over the URL-valued names, while the scrub
# still clears the keys so no stale credential is passed to a fixture.
SUPABASE_URL_NAMES=(
  SUPABASE_URL
  VITE_SUPABASE_URL
)

# Neutralize every Supabase name in THIS shell. Called by a suite that wants to
# be hermetic by construction, so a developer or CI job that exported the Vite
# build variables can still run it — the suite drops them rather than refusing.
neutralize_supabase_env() {
  local n
  for n in "${SUPABASE_ENV_NAMES[@]}"; do
    unset "$n" 2>/dev/null || true
  done
  return 0
}

# Fail closed if any URL-valued Supabase name points at a non-loopback host.
# Run this AFTER neutralize_supabase_env: it then acts as a backstop that catches
# a spelling the neutralize list does not cover, rather than a routine abort for
# a developer who legitimately has VITE_SUPABASE_URL exported.
# Returns 1 (and prints the offending variable) so the caller can abort.
assert_hermetic() {
  local n v bad=0
  for n in "${SUPABASE_URL_NAMES[@]}"; do
    v="${!n:-}"
    if ! _is_loopback "$v"; then
      printf 'FAIL  hermeticity: %s points at a non-loopback host\n' "$n" >&2
      printf '      value: %s\n' "$v" >&2
      bad=1
    fi
  done
  if [ "$bad" -ne 0 ]; then
    printf '      This suite must not reach a live project. Neutralize the\n' >&2
    printf '      variable (all spellings: %s) or point it at loopback.\n' "${SUPABASE_ENV_NAMES[*]}" >&2
    return 1
  fi
  return 0
}
