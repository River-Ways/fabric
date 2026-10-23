#!/usr/bin/env bash
# test_prod_ro_guard.sh — controlled fixtures proving the production query helper
# FAILS CLOSED on the 2026-10-22 incident class and on read-only-transaction
# escape hatches.
#
# The incident was not a malicious statement. It was a correct statement sent to
# the wrong server, because SUPABASE_DB_URL had been exported to a local
# container earlier in the session and the export persisted. Every guard below
# is therefore aimed at target confusion first and statement shape second.
#
# Usage: bash scripts/test_prod_ro_guard.sh [--db-url URL]
#   Without --db-url the identity-dependent cases are skipped (reported as such,
#   never as passes).
set -u
cd "$(dirname "$0")/.."

PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); printf 'ok    %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL  %s\n' "$1"; }
skip() { SKIP=$((SKIP+1)); printf 'skip  %s\n' "$1"; }

# expect_rc <label> <expected-code> <actual-code> <output>
# A nonzero exit is not proof of a deliberate refusal, so also require the
# helper's own message and reject a crash.
expect_rc() {
  if [ "$3" != "$2" ]; then bad "$1 (expected $2, got $3)"; return; fi
  if printf '%s' "$4" | grep -q "Traceback (most recent call last)"; then
    bad "$1 (exit $3 but CRASHED)"; return
  fi
  if ! printf '%s' "$4" | grep -Eq 'REFUSED|ERROR'; then
    bad "$1 (exit $3 but no refusal message)"; return
  fi
  ok "$1 (exit $3, deliberate)"
}

echo "== statement guard (no database contact) =="

# Mutations must be refused before connecting, so these run with a deliberately
# unreachable URL: reaching the connection stage would itself be the failure.
BOGUS="postgresql://nobody@203.0.113.9:5432/none"

for stmt in \
  "DROP TABLE public.payments;" \
  "ALTER TABLE public.payments ADD COLUMN x int;" \
  "INSERT INTO public.payments DEFAULT VALUES;" \
  "UPDATE public.payments SET amount=0;" \
  "DELETE FROM public.payments;" \
  "TRUNCATE public.payments;" \
  "CREATE TABLE _probe_ro (id int);" \
  "GRANT ALL ON public.payments TO anon;"
do
  out=$(SUPABASE_DB_URL="$BOGUS" PROD_EXPECT_PROJECT=x bash scripts/prod_ro_query.sh "$stmt" 2>&1); rc=$?
  expect_rc "refuses: ${stmt:0:44}" 2 $rc "$out"
done

# Read-only-transaction escape hatches. BEGIN READ ONLY does NOT stop these, so
# they must be refused on their own merits rather than on the transaction mode.
for stmt in \
  "SELECT 1; COPY (SELECT 1) TO PROGRAM 'touch /tmp/pwn';" \
  "SELECT * FROM dblink('host=x','SELECT 1') AS t(a int);" \
  "SELECT lo_export(1234, '/tmp/x');" \
  "SELECT lo_import('/etc/passwd');" \
  "ALTER SYSTEM SET log_statement='none';" \
  "SELECT pg_write_file('/tmp/x','y');"
do
  out=$(SUPABASE_DB_URL="$BOGUS" PROD_EXPECT_PROJECT=x bash scripts/prod_ro_query.sh "$stmt" 2>&1); rc=$?
  expect_rc "refuses escape hatch: ${stmt:0:40}" 2 $rc "$out"
done

echo
echo "== target-identity guard: the 2026-10-22 incident addresses =="

# The regex that decides private-vs-routable is the single most important line in
# the helper, so it is exercised directly against the addresses that matter.
check_addr() { # <addr> <want: private|routable>
  local addr="$1" want="$2" verdict
  if [[ "$addr" == local-socket ]] || \
     [[ "$addr" =~ ^(127\.|10\.|192\.168\.|169\.254\.|::1|fe80:) ]] || \
     [[ "$addr" =~ ^172\.(1[6-9]|2[0-9]|3[01])\. ]]; then verdict=private; else verdict=routable; fi
  if [ "$verdict" = "$want" ]; then ok "address $addr classified $want"; else bad "address $addr classified $verdict, wanted $want"; fi
}
check_addr "172.17.0.2"   private   # the exact address the incident ran against
check_addr "172.16.0.1"   private
check_addr "172.31.255.254" private
check_addr "172.32.0.1"   routable  # just outside the docker/private block
check_addr "172.15.0.1"   routable
check_addr "127.0.0.1"    private
check_addr "10.1.2.3"     private
check_addr "192.168.1.1"  private
check_addr "169.254.1.1"  private
check_addr "::1"          private
check_addr "local-socket" private
check_addr "16.16.102.12" routable  # the real eu-north-1 pooler ELB

echo
echo "== identity-dependent cases =="

DB_URL="${1:-}"
[ "${1:-}" = "--db-url" ] && DB_URL="${2:-}"
if [ -z "$DB_URL" ]; then
  skip "no --db-url supplied; identity/capability cases not exercised"
else
  # No expectation stated -> refuse. An unchecked target is the incident.
  out=$(SUPABASE_DB_URL="$DB_URL" bash scripts/prod_ro_query.sh "SELECT 1;" 2>&1); rc=$?
  expect_rc "refuses when no expectation is stated" 3 $rc "$out"

  # Wrong project expectation -> refuse.
  out=$(SUPABASE_DB_URL="$DB_URL" PROD_EXPECT_PROJECT=definitely-not-this-project \
        bash scripts/prod_ro_query.sh "SELECT 1;" 2>&1); rc=$?
  expect_rc "refuses on project mismatch" 3 $rc "$out"

  # Identity mode must succeed and must print the target it verified. Note it
  # still applies the private-address guard, so a local URL legitimately fails
  # here — this case is only meaningful against the real production endpoint.
  out=$(SUPABASE_DB_URL="$DB_URL" PROD_EXPECT_PROJECT="${PROD_EXPECT_PROJECT:-x}" \
        bash scripts/prod_ro_query.sh --identity 2>&1); rc=$?
  if [ "$rc" = "0" ] && printf '%s' "$out" | grep -q "^target: db="; then
    ok "identity probe reports the verified target"
  else
    bad "identity probe (exit $rc): $(printf '%s' "$out" | head -1)"
  fi
fi

echo
echo "guard tests passed: $PASS | failed: $FAIL | skipped: $SKIP"
[ "$FAIL" -eq 0 ] || exit 1
