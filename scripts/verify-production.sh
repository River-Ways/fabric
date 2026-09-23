#!/usr/bin/env bash
# Avenize Production Contract verification.
# Fails (exit 1) if any expected production object is missing or a required
# live subsystem probe fails. A Vercel build/deploy alone is never a production
# readiness signal.
set -u

BASE="${SUPABASE_URL:-${VITE_SUPABASE_URL:-}}"; BASE="${BASE%/}"
KEY="${SUPABASE_SERVICE_ROLE_KEY:-${SUPABASE_KEY:-${SUPABASE_ANON_KEY:-${VITE_SUPABASE_ANON_KEY:-}}}}"
APP_URL="${APP_URL:-https://app.avenize.com}"

# ---------------------------------------------------------------------------
# Certification target allowlist (default-DENY) — see scripts/lib/production-hosts.sh
#
# A green run of this script is a statement about the host it was pointed at.
# Previously any APP_URL could print "PRODUCTION READY" — a Vercel deployment,
# a PR preview, a localhost server, or a typo would each exit 0 with that
# verdict, and the only thing preventing a wrong conclusion was the reader
# noticing one "Frontend PASS" line. Prose in the docs did not enforce it.
#
# The host list lives in ONE shared file so this script, e2e-production.sh and
# the governance checks cannot drift apart again.
# ---------------------------------------------------------------------------
_HOSTLIB="$(dirname "$0")/lib/production-hosts.sh"
[ -r "$_HOSTLIB" ] || { printf 'ERROR: cannot read %s\n' "$_HOSTLIB"; exit 2; }
# shellcheck source=lib/production-hosts.sh
. "$_HOSTLIB"

APP_HOST="$(avenize_host_of "$APP_URL")"
CERTIFY=0
is_approved_production_host "$APP_URL" && CERTIFY=1

CHECK_HOST_ONLY=0
for arg in "$@"; do [ "$arg" = "--check-host-only" ] && CHECK_HOST_ONLY=1; done

PASS=0
FAIL=0
line()  { printf '%s\n' "$*"; }
pass()  { PASS=$((PASS+1)); line "$(printf '%-22s PASS  %s' "$1" "$2")"; }
fail()  { FAIL=$((FAIL+1)); line "$(printf '%-22s FAIL  %s' "$1" "$2")"; }
WARN=0
warn()  { WARN=$((WARN+1)); line "$(printf '%-22s WARN  %s' "$1" "$2")"; }

# Refuse a non-approved host BEFORE any probing. A refused host must not reach
# the network and must not be able to print a certification verdict.
if [ "$CERTIFY" != "1" ]; then
  if [ "$CHECK_HOST_ONLY" = "1" ]; then
    line "HOST REFUSED: $APP_HOST (approved: $AVENIZE_APPROVED_HOSTS)"
    exit 3
  fi
  line "Avenize Production Contract"
  line "──────────────────────────"
  line ""
  fail "Certification target" "$APP_HOST is not an approved production host"
  line ""
  line "Refused: this host cannot produce a production certification."
  line "Approved production host(s): $AVENIZE_APPROVED_HOSTS"
  line "To probe a non-production host, run the contract checks directly —"
  line "they are not a certification and this script will not label them as one."
  line ""
  line "Checks passed: $PASS | Checks failed: $FAIL | Not confirmable: ${WARN:-0}"
  line "RESULT: NOT READY (not an approved production host)"
  exit 3
fi

if [ "$CHECK_HOST_ONLY" = "1" ]; then
  line "HOST APPROVED: $APP_HOST"
  exit 0
fi

if [ -n "$APP_URL" ] && { [ -z "$BASE" ] || [ -z "$KEY" ]; }; then
  # Capture headers so a Cloudflare managed challenge can be distinguished from
  # a genuinely empty response. Reporting "set SUPABASE_URL/SUPABASE_KEY" for a
  # WAF block sends the reader to fix the wrong thing.
  CAL_HDR=$(curl -s -D - -o /dev/null --max-time 25 "$APP_URL/" 2>/dev/null || true)
  if printf '%s' "$CAL_HDR" | grep -qi '^cf-mitigated: challenge'; then
    line "BLOCKED_EXTERNAL: $APP_URL answered with a Cloudflare managed challenge."
    line "  The deployed bundle (and therefore the publishable URL+key) cannot be read."
    line "  This is an environmental block, not a configuration error and not a"
    line "  production defect. Run from a Cloudflare-permitted egress, or pass"
    line "  SUPABASE_URL/SUPABASE_KEY explicitly to skip self-calibration."
    exit 3
  fi
  INDEX=$(curl -fs "$APP_URL/" 2>/dev/null || true)
  BUNDLE=$(printf '%s' "$INDEX" | grep -oE '/assets/[A-Za-z0-9_-]+\.js' | head -1)
  if [ -n "$BUNDLE" ]; then
    JS=$(curl -fs "${APP_URL}${BUNDLE}" 2>/dev/null || true)
    SB_URL=$(printf '%s' "$JS" | grep -oE 'https://[0-9a-z]+\.supabase\.co' | head -1)
    SB_KEY=$(printf '%s' "$JS" | grep -oE 'sb_(publishable|anon)_[A-Za-z0-9_\-]+' | head -1)
    if [ -n "$SB_URL" ] && [ -n "$SB_KEY" ]; then BASE="$SB_URL"; KEY="$SB_KEY"; line "self-calibrated Supabase URL+publishable key from $APP_URL"; fi
  fi
fi

if [ -z "$BASE" ] || [ -z "$KEY" ]; then line "ERROR: set SUPABASE_URL/SUPABASE_KEY (or pass APP_URL to self-calibrate)"; exit 2; fi
export SUPABASE_URL="$BASE"; export SUPABASE_KEY="$KEY"

line ""; line "Avenize Production Contract"; line "──────────────────────────"; line ""

probe_table() {
  # $1 = label, $2 = table. 404 / PGRST205 is a real failure; 401/403 means the
  # table exists and RLS is correctly refusing an anonymous publishable key.
  local label="$1" table="$2" code body
  body=$(curl -s -w '\n%{http_code}' "$BASE/rest/v1/$table?select=*&limit=0" -H "apikey: $KEY" 2>/dev/null || printf '\n000')
  code=$(printf '%s' "$body" | tail -n1)
  body=$(printf '%s' "$body" | sed '$d')
  if printf '%s' "$body" | grep -qE 'PGRST20[125]|not find the table|does not exist'; then
    fail "$label" "table $table missing from the live schema"
  else
    case "$code" in
      200|206|401|403) pass "$label" "table $table present (HTTP $code)" ;;
      000) fail "$label" "table $table unreachable (no response)" ;;
      *) fail "$label" "table $table unexpected HTTP $code" ;;
    esac
  fi
}

probe_rpc() {
  # $1 = label, $2 = rpc.
  # An empty-body POST cannot distinguish "not deployed" from "needs arguments":
  # PostgREST answers PGRST202 for both. probe_rpc_presence.py resolves this by
  # probing with the parameter names recorded in the production contract, so a
  # deployed function answers with a permission/validation status instead.
  local label="$1" rpc="$2" verdict
  verdict=$(python3 scripts/probe_rpc_presence.py "$rpc" "$BASE" "$KEY" 2>/dev/null || printf 'UNKNOWN')
  case "$verdict" in
    PRESENT) pass "$label" "rpc $rpc present in the live schema" ;;
    MISSING) fail "$label" "rpc $rpc missing from the live schema" ;;
    *)       warn "$label" "rpc $rpc not confirmable without a service-role key" ;;
  esac
}

code=$(curl -s -o /dev/null -w '%{http_code}' -H "apikey: $KEY" "$BASE/auth/v1/health" || true)
[ "$code" = "200" ] && pass "Auth" "health endpoint reachable" || fail "Auth" "health endpoint HTTP $code"

if python3 scripts/verify_production_contract.py --frontend-only > /tmp/avenize-contract-check.txt 2>&1; then
  pass "Database" "all frontend-referenced tables/views present"; pass "RPC contracts" "all frontend-referenced RPCs present, signatures match"
else
  cat /tmp/avenize-contract-check.txt | head -60; fail "Database/RPC" "contract broken — see supabase/contract/verification_report.json"
fi

# --- Client-critical workflow chain ---
for table in businesses staff contacts deals tasks projects meetings meeting_captures lead_requests quotes sales_orders events invoices payments; do
  probe_table "Client workflow" "$table"
done

# --- Attendance (P0 clock-out) ---
# Attendance was a live P0 defect and this gate did not probe it, so the defect
# was invisible to the only automated production check. Probe the lifecycle the
# UI actually calls, plus the tables its readers query.
for table in attendance_records attendance_policies attendance_events; do
  probe_table "Attendance" "$table"
done
for rpc in clock_in_staff clock_out_staff; do
  probe_rpc "Attendance" "$rpc"
done

# --- Operational Intelligence ---
for table in operational_intelligence_cases operational_intelligence_case_actions operational_intelligence_saved_views; do
  probe_table "Ops intelligence" "$table"
done
for rpc in transition_operational_intelligence_case set_operational_intelligence_case_owner bulk_transition_operational_intelligence_cases; do
  probe_rpc "Ops intelligence" "$rpc"
done
for fn in platform-health-check; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -X OPTIONS -H "apikey: $KEY" "$BASE/functions/v1/$fn" || true)
  case "$code" in 200|204|400|401|403|405) pass "Ops intelligence" "edge function $fn reachable (HTTP $code)" ;; *) fail "Ops intelligence" "edge function $fn unreachable (HTTP ${code:-none})" ;; esac
done
# Internal SECURITY DEFINER event handler must never be client-callable.
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/rest/v1/rpc/handler_operational_intelligence_event" -H "apikey: $KEY" -H 'Content-Type: application/json' -d '{"p_event_id":null}' || true)
case "$code" in 401|403|404) pass "Ops intelligence" "internal event handler is not client-callable (HTTP $code)" ;; *) fail "Ops intelligence" "internal event handler is unexpectedly callable (HTTP ${code:-none})" ;; esac

# --- Payments ---
for rpc in request_plan_payment plan_price_cents plan_price_usd_cents my_payment_request; do
  probe_rpc "Payments" "$rpc"
done
for fn in subscription-management paystack-webhook paystack-verify; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -X OPTIONS -H "apikey: $KEY" "$BASE/functions/v1/$fn" || true)
  case "$code" in 200|204|400|401|403|405) pass "Payments" "edge function $fn reachable (HTTP $code)" ;; *) fail "Payments" "edge function $fn unreachable (HTTP ${code:-none})" ;; esac
done

# --- Email / communications ---
code=$(curl -s -o /tmp/avenize-mail-rpc.txt -w '%{http_code}' -X POST "$BASE/rest/v1/rpc/queue_email" -H "apikey: $KEY" -H 'Content-Type: application/json' -d '{}' || true)
probe_rpc "Email" queue_email
for fn in email-service resend-webhook send-welcome-email; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -X OPTIONS -H "apikey: $KEY" "$BASE/functions/v1/$fn" || true)
  case "$code" in 200|204|400|401|403|405) pass "Email" "edge function $fn reachable (HTTP $code)" ;; *) fail "Email" "edge function $fn unreachable (HTTP ${code:-none})" ;; esac
done

# --- Core platform functions ---
for fn in api-gateway ask-avenize parse-intent execute-automation dispatch-webhooks resend-webhook capture-process; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -X OPTIONS -H "apikey: $KEY" "$BASE/functions/v1/$fn" || true)
  case "$code" in 200|204|400|401|403|405) pass "Platform functions" "$fn reachable (HTTP $code)" ;; *) fail "Platform functions" "$fn unreachable (HTTP ${code:-none})" ;; esac
done

body=$(curl -s --max-time 20 "$APP_URL" || true)
if printf '%s' "$body" | grep -q '/assets/index-'; then pass "Frontend" "$APP_URL serves the SPA shell"; else fail "Frontend" "$APP_URL did not return the SPA shell"; fi

# --- Deployment revision (commit -> host) ---
# Proves the host serves the commit under test. Without this the gate can only
# say "something is deployed", which is not the same as "my commit is live".
if [ -f scripts/verify-deployment-revision.mjs ]; then
  rev_out=$(APP_URL="$APP_URL" node scripts/verify-deployment-revision.mjs 2>&1); rev_code=$?
  rev_served=$(printf '%s' "$rev_out" | sed -n 's/^LIVE SERVED REVISION: //p' | head -1)
  rev_expected=$(printf '%s' "$rev_out" | sed -n 's/^EXPECTED COMMIT: //p' | head -1)
  if [ "$rev_code" = "0" ]; then
    pass "Deployment revision" "host serves the expected commit (${rev_served:0:12})"
  elif [ "$rev_code" = "6" ]; then
    # Environmental, and reported as such: the host is behind a Cloudflare
    # managed challenge we must not bypass, so the revision is unreadable. This
    # is neither proof of a stale deploy nor proof of a correct one, so it is
    # NOT counted as a pass and NOT counted as a failure.
    warn "Deployment revision" "BLOCKED_EXTERNAL: Cloudflare challenge prevented reading the served revision"
  else
    fail "Deployment revision" "expected ${rev_expected:0:12}, served ${rev_served:-<none>} (exit $rev_code) - production is NOT this commit"
  fi
fi

line ""; line "Checks passed: $PASS | Checks failed: $FAIL | Not confirmable: ${WARN:-0}"
line "Certification target: $APP_HOST (approved production host)"
# READY requires BOTH no failures AND nothing left unverified. Printing
# "PRODUCTION READY" while a check was skipped is a claim without evidence —
# the exact thing this gate exists to prevent. Anything unconfirmed keeps the
# verdict off READY and names the count, so the reader knows why.
if [ "$FAIL" = "0" ] && [ "${WARN:-0}" = "0" ]; then
  line "RESULT: PRODUCTION READY"
  exit 0
elif [ "$FAIL" != "0" ]; then
  line "RESULT: NOT READY ($FAIL failing checks)"
  exit 1
else
  line "RESULT: NOT READY (${FAIL} failing, ${WARN} unconfirmed — not certified)"
  exit 1
fi
