#!/usr/bin/env bash
# Production gate: fail closed, provision a disposable confirmed account only
# when admin credentials are available, and clean it up on exit.
set -u
APP_URL="${APP_URL:-https://app.avenize.com/app}"
BASE="${SUPABASE_URL:-}"; KEY="${SUPABASE_KEY:-}"; SERVICE_KEY="${SUPABASE_SERVICE_ROLE_KEY:-}"
EMAIL="${E2E_EMAIL:-}"; PASSWORD="${E2E_PASSWORD:-}"; DISPOSABLE_USER=""; BUSINESS_ID=""; PASS=0; FAIL=0
pass(){ PASS=$((PASS+1)); printf '%-30s PASS  %s\n' "$1" "$2"; }
fail(){ FAIL=$((FAIL+1)); printf '%-30s FAIL  %s\n' "$1" "$2"; }

# Certification target allowlist (default-DENY), shared with verify-production.sh.
# Without this, this script printed "RESULT: E2E READY" and exited 0 for ANY
# APP_URL — the same false-certification defect the production gate had. A
# journey passing against a preview deployment is not a production result.
_HOSTLIB="$(dirname "$0")/lib/production-hosts.sh"
[ -r "$_HOSTLIB" ] || { printf 'ERROR: cannot read %s\n' "$_HOSTLIB"; exit 2; }
# shellcheck source=lib/production-hosts.sh
. "$_HOSTLIB"
APP_HOST="$(avenize_host_of "$APP_URL")"
if ! is_approved_production_host "$APP_URL"; then
  printf 'Avenize Production Journey\n──────────────────────────\n\n'
  fail "Certification target" "$APP_HOST is not an approved production host"
  printf '\nRefused: this host cannot produce an E2E certification.\n'
  printf 'Approved production host(s): %s\n' "$AVENIZE_APPROVED_HOSTS"
  printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"
  printf 'RESULT: E2E NOT READY (not an approved production host)\n'
  exit 3
fi

cleanup(){
  if [ -n "$BUSINESS_ID" ] && [ -n "$SERVICE_KEY" ]; then
    curl -sS -X DELETE "$BASE/rest/v1/businesses?id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  fi
  if [ -n "$DISPOSABLE_USER" ] && [ -n "$SERVICE_KEY" ]; then
    curl -sS -X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  fi
}
trap cleanup EXIT
pass(){ PASS=$((PASS+1)); printf '%-30s PASS  %s\n' "$1" "$2"; }
fail(){ FAIL=$((FAIL+1)); printf '%-30s FAIL  %s\n' "$1" "$2"; }
FRONTEND_URL="$APP_URL"; [[ "$FRONTEND_URL" == */app ]] || FRONTEND_URL="${FRONTEND_URL%/}/app"
if [ -z "$BASE" ] || [ -z "$KEY" ]; then
  INDEX=$(curl -fsSL "$FRONTEND_URL/" 2>/dev/null || true)
  BUNDLE=$(printf '%s' "$INDEX" | grep -oE '/assets/[A-Za-z0-9_-]+\.js' | head -1)
  if [ -n "$BUNDLE" ]; then
    JS=$(curl -fsSL "${FRONTEND_URL%/app}${BUNDLE}" 2>/dev/null || true)
    [ -n "$BASE" ] || BASE=$(printf '%s' "$JS" | grep -oE 'https://[0-9a-z]+\.supabase\.co' | head -1)
    [ -n "$KEY" ] || KEY=$(printf '%s' "$JS" | grep -oE 'sb_(publishable|anon)_[A-Za-z0-9_-]+' | head -1)
  fi
fi
[ -n "$BASE" ] || fail "config/supabase" "Supabase URL unavailable"; [ -n "$KEY" ] || fail "config/supabase" "publishable key unavailable"
if [ -z "$EMAIL" ] || [ -z "$PASSWORD" ]; then [ -n "$SERVICE_KEY" ] || fail "config/admin" "service role required when no dedicated E2E account is configured"; fi
[ "$FAIL" -eq 0 ] || { printf '\nRESULT: E2E NOT READY\n'; exit 1; }
AUTH=(-H "apikey: $KEY" -H "Content-Type: application/json")
rpc(){ curl -sS -X POST "$BASE/rest/v1/rpc/$1" "${AUTH[@]}" -H "Authorization: Bearer $2" -d "$3"; }
rest(){ curl -sS -X "$1" "$BASE/rest/v1/$2" "${AUTH[@]}" -H "Authorization: Bearer $3" -H "Prefer: return=representation" -d "${4:-}"; }
printf '\nAvenize Production Journey\n──────────────────────────\n'
CODE=$(curl -sS -L -o /dev/null -w '%{http_code}' "$FRONTEND_URL"); [ "$CODE" = "200" ] && pass "frontend" "$FRONTEND_URL returned 200" || fail "frontend" "returned final HTTP $CODE"
for FN in subscription-management paystack-webhook email-service campaign-send; do CODE=$(curl -sS -o /dev/null -w '%{http_code}' -X OPTIONS "$BASE/functions/v1/$FN" -H "apikey: $KEY"); [ "$CODE" != "404" ] && pass "edge/$FN" "deployed (HTTP $CODE)" || fail "edge/$FN" "function missing"; done
if [ -z "$EMAIL" ] || [ -z "$PASSWORD" ]; then
  STAMP=$(date +%s); EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ); EMAIL="e2e-${STAMP}@example.com"; PASSWORD="E2e!${STAMP}aZ#x"
  CREATED=$(curl -sS -X POST "$BASE/auth/v1/admin/users" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" -H "Content-Type: application/json" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\",\"email_confirm\":true,\"user_metadata\":{\"source\":\"production_e2e\"}}")
  DISPOSABLE_USER=$(printf '%s' "$CREATED" | python3 -c "import sys,json; print(json.load(sys.stdin).get('id') or '')" 2>/dev/null || true)
  [ -n "$DISPOSABLE_USER" ] && pass "auth/provision" "disposable confirmed E2E user created" || fail "auth/provision" "Admin API could not create disposable user"
else
  EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
LOGIN=$(curl -sS -X POST "$BASE/auth/v1/token?grant_type=password" "${AUTH[@]}" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
TOKEN=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token') or '')" 2>/dev/null || true)
USER_ID=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user',{}).get('id') or '')" 2>/dev/null || true)
[ -n "$TOKEN" ] && pass "auth/login" "E2E account authenticated" || fail "auth/login" "E2E account could not authenticate"
if [ -n "$TOKEN" ]; then
  if [ -n "$DISPOSABLE_USER" ]; then
    NAME="Avenize E2E ${STAMP}"; ONBOARD=$(rpc create_business_and_owner "$TOKEN" "{\"p_business_name\":\"$NAME\",\"p_industry\":\"testing\",\"p_staff_name\":\"E2E Bot\",\"p_job_title\":\"Owner\"}")
    if printf '%s' "$ONBOARD" | grep -qiE 'business_id|success|created'; then pass "auth/onboarding" "new account can complete onboarding"; else fail "auth/onboarding" "onboarding failed: $(printf '%s' "$ONBOARD" | head -c 180)"; fi
  fi
  STAFF=$(curl -sS "$BASE/rest/v1/staff?select=id,business_id,active,is_active,user_id&user_id=eq.${USER_ID}&limit=1" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN")
  BUSINESS_ID=$(printf '%s' "$STAFF" | python3 -c "import sys,json; rows=json.load(sys.stdin); print((rows[0].get('business_id') if rows else '') or '')" 2>/dev/null || true)
  if [ -n "$BUSINESS_ID" ]; then pass "auth/membership" "authenticated user's own staff membership resolves"; else fail "auth/membership" "authenticated user's business membership did not resolve"; fi
  if [ -n "$BUSINESS_ID" ]; then
    for SPEC in "business_brain|{\"p_business_id\":\"$BUSINESS_ID\"}" "current_metrics|{\"p_business_id\":\"$BUSINESS_ID\"}" "open_recommendations|{\"p_business_id\":\"$BUSINESS_ID\",\"p_limit\":10}"; do
      FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY")
      if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi
    done
    CONTACT=$(rest POST "contacts" "$TOKEN" "{\"business_id\":\"$BUSINESS_ID\",\"full_name\":\"E2E Contact\",\"email\":\"e2e-${STAMP}@example.com\"}")
    CONTACT_ID=$(printf '%s' "$CONTACT" | python3 -c "import sys,json; r=json.load(sys.stdin); print((r[0].get('id') if isinstance(r,list) and r else '') or '')" 2>/dev/null || true)
    [ -n "$CONTACT_ID" ] && pass "crm/contact" "contact create persists through RLS" || fail "crm/contact" "contact create failed"
    DEAL=$(rest POST "deals" "$TOKEN" "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"E2E Deal\",\"contact_name\":\"E2E Contact\",\"contact_id\":\"$CONTACT_ID\",\"stage\":\"active\",\"value\":100000,\"probability\":50}")
    DEAL_ID=$(printf '%s' "$DEAL" | python3 -c "import sys,json; r=json.load(sys.stdin); print((r[0].get('id') if isinstance(r,list) and r else '') or '')" 2>/dev/null || true)
    [ -n "$DEAL_ID" ] && pass "crm/deal" "deal create persists through RLS" || fail "crm/deal" "deal create failed"
    TASK=$(rest POST "tasks" "$TOKEN" "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"E2E Task\",\"status\":\"todo\",\"priority\":\"medium\",\"created_by\":\"$USER_ID\"}")
    TASK_ID=$(printf '%s' "$TASK" | python3 -c "import sys,json; r=json.load(sys.stdin); print((r[0].get('id') if isinstance(r,list) and r else '') or '')" 2>/dev/null || true)
    [ -n "$TASK_ID" ] && pass "tasks/create" "task create persists through RLS" || fail "tasks/create" "task create failed"
    EVENT=$(rest POST "events" "$TOKEN" "{\"business_id\":\"$BUSINESS_ID\",\"organizer_id\":\"$USER_ID\",\"title\":\"E2E Event\",\"event_type\":\"event\",\"start_time\":\"$EVENT_TIME\",\"all_day\":false}")
    EVENT_ID=$(printf '%s' "$EVENT" | python3 -c "import sys,json; r=json.load(sys.stdin); print((r[0].get('id') if isinstance(r,list) and r else '') or '')" 2>/dev/null || true)
    [ -n "$EVENT_ID" ] && pass "calendar/create" "calendar event persists through RLS" || fail "calendar/create" "calendar event create failed"
  fi
  for SPEC in 'my_payment_request|{}' 'resolve_current_user_context|{}'; do FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY"); if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi; done
  for CURRENCY in NGN USD; do
    CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/subscription-management" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"action\":\"createCheckout\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\",\"currency\":\"$CURRENCY\"}")
    if printf '%s' "$CHECKOUT" | grep -q 'authorizationUrl'; then pass "payments/$CURRENCY" "canonical Paystack checkout initialized"; else fail "payments/$CURRENCY" "canonical checkout failed: $(printf '%s' "$CHECKOUT" | head -c 180)"; fi
  done
fi
printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ] && printf 'RESULT: E2E READY\n' && exit 0; printf 'RESULT: E2E NOT READY\n'; exit 1
