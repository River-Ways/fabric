#!/usr/bin/env bash
# Type-check every Supabase edge function with Deno.
#
# Edge functions run on Deno at runtime, which does NOT type-check — a broken
# type only surfaces when the function is invoked in production. This gate
# makes `deno check` part of CI so edge-function drift is caught pre-merge.
#
# --node-modules-dir=none: the repo root package.json would otherwise make
# Deno resolve npm: specifiers from a local node_modules that does not exist
# in CI; "none" resolves them from the global cache instead.
set -u

# CI installs deno on PATH; a local run may only have node_modules/.bin/deno.
# Resolving it here keeps this script usable in both places instead of failing
# with "command not found" and reporting a false TYPE ERRORS verdict.
DENO="${DENO_BIN:-}"
if [ -z "$DENO" ]; then
  if command -v deno >/dev/null 2>&1; then
    DENO="$(command -v deno)"
  elif [ -x ./node_modules/.bin/deno ]; then
    DENO="./node_modules/.bin/deno"
  else
    echo "deno not found: install it (CI uses denoland/setup-deno@v2) or set DENO_BIN" >&2
    exit 127
  fi
fi

FAIL=0
COUNT=0

# Supabase Edge Functions must use the locked npm SDK. esm.sh has served
# different bytes for the same tslib URL across CI runners, making Deno's
# integrity check nondeterministic. Prevent the CDN import from returning.
if grep -R -n -E 'https://esm\\.sh/@supabase/supabase-js@' supabase/functions --include='*.ts'; then
  echo "FAIL  Edge Functions must use npm:@supabase/supabase-js, not esm.sh"
  FAIL=1
fi
for f in supabase/functions/*/index.ts; do
  COUNT=$((COUNT+1))
  if "$DENO" check --node-modules-dir=none "$f" > /tmp/edge-check.log 2>&1; then
    echo "PASS  $f"
  else
    echo "FAIL  $f"
    tail -8 /tmp/edge-check.log
    FAIL=1
  fi
done

echo ""
if [ "$FAIL" = "0" ]; then
  echo "edge functions: $COUNT/$COUNT type-check clean"
else
  echo "edge functions: TYPE ERRORS — fix before merging"
fi

# Run the edge-function unit tests. Without this they are never executed by any
# workflow, so a stale fixture or a routing regression can sit in the repository
# indefinitely while CI reports green.
if "$DENO" test --node-modules-dir=none --allow-all supabase/functions/_shared/; then
  echo "edge function tests: PASS"
else
  echo "edge function tests: FAILED — fix before merging"
  FAIL=1
fi

exit $FAIL
