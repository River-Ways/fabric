#!/usr/bin/env bash
# Avenize Production Contract verification.
# Fails (exit 1) if any expected production object is missing or a required
# live subsystem probe fails. A Vercel build/deploy alone is never a production
# readiness signal.
set -u

BASE="${SUPABASE_URL:-${VITE_SUPABASE_URL:-}}"; BASE="${BASE%/}"
KEY="${SUPABASE_SERVICE_ROLE_KEY:-${SUPABASE_KEY:-${SUPABASE_ANON_KEY:-${VITE_SUPABASE_ANON_KEY:-}}}}"
APP_URL="${APP_URL:-https://app.avenize.com}"
PASS=0
FAIL=0
line()  { printf '%s\n' "$*"; }
pass()  { PASS=$((PASS+1)); line "$(printf '%-22s PASS  %s' "$1" "$2")"; }
fail()  { FAIL=$((FAIL+1)); line "$(printf '%-22s FAIL  %s' "$1" "$2")"; }
WARN=0
warn()  { WARN=$((WARN+1)); line "$(printf '%-22s WARN  %s' "$1" "$2")"; }
# A check that could not be completed is NOT a pass. `--allow-unconfirmed` lets
# an operator run an informational pass deliberately; the default fails closed.
ALLOW_UNCONFIRMED=0
for a in "$@"; do [ "$a" = "--allow-unconfirmed" ] && ALLOW_UNCONFIRMED=1; done

if [ -n "$APP_URL" ] && { [ -z "$BASE" ] || [ -z "$KEY" ]; }; then
  # -L: the app host answers the bare root with a 307 to /app, so a fetch that
  # does not follow redirects returns an empty body and calibration aborts.
  INDEX=$(curl -fsL --max-time 20 "$APP_URL/" 2>/dev/null || true)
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
    DRIFT)   fail "$label" "rpc $rpc exists under a DIFFERENT signature than the manifest records" ;;
    *)       warn "$label" "rpc $rpc not confirmable without a service-role key" ;;
  esac
}

code=$(curl -s -o /dev/null -w '%{http_code}' -H "apikey: $KEY" "$BASE/auth/v1/health" || true)
[ "$code" = "200" ] && pass "Auth" "health endpoint reachable" || fail "Auth" "health endpoint HTTP $code"

if python3 scripts/verify_production_contract.py --include-backend > /tmp/avenize-contract-check.txt 2>&1; then
  pass "Database" "all frontend- and edge-referenced tables/views present"; pass "RPC contracts" "all frontend- and edge-referenced RPCs present, signatures match"
else
  cat /tmp/avenize-contract-check.txt | head -60; fail "Database/RPC" "contract broken — see supabase/contract/verification_report.json"
fi

# A table can exist while a column the frontend reads does not (the "shadowed
# shape" class). Object-level checks report such a table healthy, so probe the
# columns the frontend actually selects/filters on as well.
# Both a drift result (exit 1) and an inconclusive result (exit 2) fail closed,
# but they are NOT the same finding and must not be reported as one: the probe
# returns 2 when it reached no column at all (every read RLS-denied), which is a
# credential gap, not schema drift. Reporting that as "column drift" sends the
# operator to apply migrations that are already present.
python3 scripts/verify_production_columns.py > /tmp/avenize-column-check.txt 2>&1
col_rc=$?
if [ "$col_rc" = "0" ]; then
  pass "Database columns" "no frontend-referenced column drift in production"
elif [ "$col_rc" = "2" ]; then
  cat /tmp/avenize-column-check.txt | tail -20
  fail "Database columns" "inconclusive — the probe could not classify enough columns (see reason above; not schema drift)"
else
  cat /tmp/avenize-column-check.txt | tail -40; fail "Database columns" "column drift — see supabase/contract/column_drift_report.json"
fi

# A policy is not an object. Neither verifier above can see one, so a change
# that only alters a row-level policy is invisible to them — which is how the
# copilot_messages item was recorded as certified on an anon probe that reads
# the same with the defect present. Ask the database for its posture directly.
python3 scripts/verify_confidentiality_posture.py > /tmp/avenize-posture-check.txt 2>&1
case $? in
  0) pass "Confidentiality" "recipient/channel-scoped policies match the declared contract" ;;
  1) cat /tmp/avenize-posture-check.txt | tail -30; fail "Confidentiality" "a confidentiality policy has been relaxed — see the violations above" ;;
  *) cat /tmp/avenize-posture-check.txt | tail -10; warn "Confidentiality" "posture not confirmable — see the reason above" ;;
esac

# --- Client-critical workflow chain ---
for table in businesses staff contacts deals tasks projects meetings meeting_captures lead_requests quotes sales_orders events invoices payments; do
  probe_table "Client workflow" "$table"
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

# Canonical checkout drift guard: the retired legacy endpoint may exist only as an
# inert tombstone. A live 200/2xx checkout response would create a second payment
# creation path and is therefore a production-blocking deployment drift.
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/functions/v1/subscription-checkout" -H "apikey: $KEY" -H 'Content-Type: application/json' -d '{}' || true)
[ "$code" = "410" ] && pass "Payments" "retired subscription-checkout is an inert HTTP 410 tombstone" || fail "Payments" "retired subscription-checkout drifted (expected HTTP 410, got ${code:-none})"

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

body=$(curl -sL --max-time 20 "$APP_URL" || true)
if printf '%s' "$body" | grep -q '/assets/index-'; then pass "Frontend" "$APP_URL serves the SPA shell"; else fail "Frontend" "$APP_URL did not return the SPA shell"; fi

line ""; line "Checks passed: $PASS | Checks failed: $FAIL | Not confirmable: ${WARN:-0}"
if [ "$FAIL" != "0" ]; then
  line "RESULT: NOT READY ($FAIL failing checks)"; exit 1
fi
if [ "${WARN:-0}" != "0" ] && [ "$ALLOW_UNCONFIRMED" != "1" ]; then
  line "RESULT: NOT CONFIRMED ($WARN checks could not be completed; pass --allow-unconfirmed to override)"
  exit 1
fi
line "RESULT: PRODUCTION READY"; exit 0
