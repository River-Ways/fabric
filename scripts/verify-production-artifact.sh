#!/usr/bin/env bash
# Independent production artifact verification. Read-only: no credentials, no
# deployment. Proves whether the live bundle is a real build or a placeholder
# build that slipped past the gates.
#
#   scripts/verify-production-artifact.sh [https://app.avenize.com]
set -euo pipefail

BASE="${1:-https://app.avenize.com}"
fail=0
shell=$(curl -fsSL --max-time 30 "$BASE/app")
assets=$(grep -oE '/assets/[A-Za-z0-9._-]+\.js' <<<"$shell" | sort -u)
[ -n "$assets" ] || { echo "FAIL: no JS assets referenced by the SPA shell"; exit 1; }

project_host_found=0
for a in $assets; do
  body=$(curl -fsSL --max-time 60 "$BASE$a" || true)
  if grep -q 'placeholder\.supabase\.co' <<<"$body"; then
    echo "FAIL: $a contains placeholder.supabase.co"
    fail=1
  fi
  if grep -qE 'https://[a-z0-9]{15,25}\.supabase\.co' <<<"$body"; then
    project_host_found=1
  fi
done

if [ "$project_host_found" -eq 0 ]; then
  echo "FAIL: no Supabase project host in any shell chunk (client cannot connect)"
  fail=1
fi

echo "checked $(wc -w <<<"$assets") shell chunk(s) on $BASE"
[ "$fail" -eq 0 ] && echo "ARTIFACT OK: live bundle is a real build" || echo "ARTIFACT BROKEN"
exit "$fail"
