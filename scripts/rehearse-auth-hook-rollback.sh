#!/usr/bin/env bash
# Rehearse the DATABASE half of the auth-email-hook rollback.
#
# A written rollback plan is not evidence that rollback works. This applies the
# migration to a scratch database, proves the objects exist and are locked down,
# then runs the rollback DDL and proves they are gone. Run it against staging
# before production approval and paste the output into the release packet.
#
# The hook URI/secret half of rollback lives in the Supabase dashboard and cannot
# be rehearsed here; it is a manual step recorded in the packet.
#
# Usage: DATABASE_URL=postgres://user:pass@host:port/db bash scripts/rehearse-auth-hook-rollback.sh
set -uo pipefail

: "${DATABASE_URL:?set DATABASE_URL to a scratch database, never production}"
MIGRATION="supabase/migrations/20261219120000_auth_email_hook_deliveries.sql"
[ -f "$MIGRATION" ] || { echo "FAIL: $MIGRATION not found (run from the repo root)"; exit 1; }

fail=0
pass() { echo "PASS  $1"; }
bad()  { echo "FAIL  $1"; fail=1; }
q()    { psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -qAt -c "$1" 2>/dev/null; }

echo "== apply migration =="
if psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -q -f "$MIGRATION" >/dev/null 2>&1; then
  pass "migration applies"
else
  bad "migration did not apply"; exit 1
fi

echo "== pre-rollback state =="
[ "$(q "select to_regclass('public.auth_email_hook_deliveries') is not null")" = "t" ] && pass "table exists" || bad "table missing"
[ "$(q "select to_regclass('public.auth_email_hook_delivery_health') is not null")" = "t" ] && pass "health view exists" || bad "health view missing"
[ "$(q "select count(*) from pg_proc where proname='claim_auth_email_hook_delivery'")" != "0" ] && pass "claim function exists" || bad "claim function missing"
if [ "$(q "select 1 from pg_roles where rolname='anon'")" = "1" ]; then
  [ "$(q "select has_function_privilege('anon','public.claim_auth_email_hook_delivery(text,text,text)','EXECUTE')")" = "f" ] \
    && pass "anon cannot execute the claim function" || bad "anon CAN execute the claim function"
fi

echo "== rollback =="
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -q <<'SQL' >/dev/null 2>&1
drop view if exists public.auth_email_hook_delivery_health;
drop function if exists public.claim_auth_email_hook_delivery(text, text, text);
drop table if exists public.auth_email_hook_deliveries;
SQL
[ $? -eq 0 ] && pass "rollback DDL runs" || bad "rollback DDL failed"

echo "== post-rollback state =="
[ "$(q "select to_regclass('public.auth_email_hook_deliveries') is null")" = "t" ] && pass "table removed" || bad "table still present"
[ "$(q "select to_regclass('public.auth_email_hook_delivery_health') is null")" = "t" ] && pass "health view removed" || bad "health view still present"
[ "$(q "select count(*) from pg_proc where proname='claim_auth_email_hook_delivery'")" = "0" ] && pass "claim function removed" || bad "claim function still present"

echo
if [ "$fail" -eq 0 ]; then
  echo "RESULT: DATABASE ROLLBACK REHEARSED"
else
  echo "RESULT: ROLLBACK REHEARSAL FAILED"
fi
exit "$fail"
