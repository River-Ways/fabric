#!/usr/bin/env bash
# Authenticated connectivity acceptance for production.
#
# Deliberately separate from artifact verification: finding a project URL proves
# configuration PRESENCE. This proves the project ANSWERS. It performs read-only
# GETs only - no sign-up, no sign-in, no writes, no user creation.
#
#   scripts/verify-production-auth.sh [https://app.avenize.com]
set -euo pipefail
BASE="${1:-https://app.avenize.com}"
fail=0

shell=$(curl -fsSL --max-time 30 "$BASE/app")
url=""; key=""
for a in $(grep -oE '/assets/[A-Za-z0-9._-]+\.js' <<<"$shell" | sort -u); do
  b=$(curl -fsSL --max-time 60 "$BASE$a" || true)
  [ -z "$url" ] && url=$(grep -oE 'https://[a-z0-9]{15,25}\.supabase\.co' <<<"$b" | head -1 || true)
  [ -z "$key" ] && key=$(grep -oE 'sb_publishable_[A-Za-z0-9_-]{10,}' <<<"$b" | head -1 || true)
done

if [ -z "$url" ]; then
  echo "FAIL: no Supabase project URL in the live bundle - the client cannot connect"
  exit 1
fi
echo "project: $url"
if [ -z "$key" ]; then
  echo "FAIL: no publishable key in the live bundle"
  exit 1
fi

health=$(curl -sS -o /tmp/_authh -w '%{http_code}' --max-time 20 "$url/auth/v1/health" -H "apikey: $key" || echo 000)
if [ "$health" = "200" ]; then echo "PASS: GoTrue health 200"; else echo "FAIL: GoTrue health $health"; fail=1; fi

rest=$(curl -sS -o /tmp/_restr -w '%{http_code}' --max-time 20 "$url/rest/v1/" -H "apikey: $key" -H "Authorization: Bearer $key" || echo 000)
case "$rest" in
  200|401) echo "PASS: PostgREST reachable ($rest)";;
  *) echo "FAIL: PostgREST unreachable ($rest)"; fail=1;;
esac

rm -f /tmp/_authh /tmp/_restr
[ "$fail" -eq 0 ] && echo "AUTH ACCEPTANCE OK (configuration present and project answering)" || echo "AUTH ACCEPTANCE FAILED"
exit "$fail"
