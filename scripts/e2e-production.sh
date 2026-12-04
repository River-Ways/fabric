#!/usr/bin/env bash
# Production gate: fail closed, require explicit opt-in for temporary test accounts,
# and never delete an existing business or successful payment ledger entry.
set -u
APP_URL="${APP_URL:-https://app.avenize.com/app}"
BASE="${SUPABASE_URL:-}"; KEY="${SUPABASE_KEY:-}"; SERVICE_KEY="${SUPABASE_SERVICE_ROLE_KEY:-}"
EMAIL="${E2E_EMAIL:-}"; PASSWORD="${E2E_PASSWORD:-}"; DISPOSABLE_USER=""; BUSINESS_ID="${PRODUCTION_E2E_BUSINESS_ID:-}"; ALLOW_TEMPORARY_DATA="${PRODUCTION_E2E_ALLOW_TEMPORARY_DATA:-0}"; CONTACT_ID=""; DEAL_ID=""; TASK_ID=""; EVENT_ID=""; PAYMENT_REFERENCES=""; PASS=0; FAIL=0
cleanup(){
  if [ -z "$SERVICE_KEY" ]; then return; fi
  if [ -n "$DISPOSABLE_USER" ]; then
    if [ -n "$BUSINESS_ID" ]; then
      curl -sS -X DELETE "$BASE/rest/v1/businesses?id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
    fi
    curl -sS -X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
    return
  fi
  # Existing E2E businesses are never deleted. Remove only records created by
  # this run and only pending checkout rows; successful payment ledger entries
  # are immutable accounting records and are deliberately retained.
  [ -n "$EVENT_ID" ] && curl -sS -X DELETE "$BASE/rest/v1/events?id=eq.${EVENT_ID}&business_id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  [ -n "$TASK_ID" ] && curl -sS -X DELETE "$BASE/rest/v1/tasks?id=eq.${TASK_ID}&business_id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  [ -n "$DEAL_ID" ] && curl -sS -X DELETE "$BASE/rest/v1/deals?id=eq.${DEAL_ID}&business_id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  [ -n "$CONTACT_ID" ] && curl -sS -X DELETE "$BASE/rest/v1/contacts?id=eq.${CONTACT_ID}&business_id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
  if [ -n "$PAYMENT_REFERENCES" ]; then
    IFS=',' read -r -a REFS <<< "$PAYMENT_REFERENCES"
    for REF in "${REFS[@]}"; do
      [ -n "$REF" ] && curl -sS -X DELETE "$BASE/rest/v1/payment_transactions?provider_reference=eq.${REF}&business_id=eq.${BUSINESS_ID}&status=in.(pending,processing)" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
      [ -n "$REF" ] && curl -sS -X DELETE "$BASE/rest/v1/payment_transactions?metadata->>internal_reference=eq.${REF}&business_id=eq.${BUSINESS_ID}&status=in.(pending,processing)" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" >/dev/null || true
    done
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
[ -n "$SERVICE_KEY" ] || fail "config/admin" "service role is required so this run can clean up only its own test artifacts"
if { [ -n "$EMAIL" ] && [ -z "$PASSWORD" ]; } || { [ -z "$EMAIL" ] && [ -n "$PASSWORD" ]; }; then fail "config/e2e" "E2E_EMAIL and E2E_PASSWORD must be supplied together"; fi
if [ -z "$EMAIL" ] || [ -z "$PASSWORD" ]; then
  [ "$ALLOW_TEMPORARY_DATA" = "1" ] || fail "config/e2e" "set E2E_EMAIL/E2E_PASSWORD or explicitly opt in with PRODUCTION_E2E_ALLOW_TEMPORARY_DATA=1"
  [ -z "$BUSINESS_ID" ] || fail "config/business" "do not set PRODUCTION_E2E_BUSINESS_ID when creating a disposable business"
  BUSINESS_ID=""
else
  [ -n "$BUSINESS_ID" ] || fail "config/business" "set PRODUCTION_E2E_BUSINESS_ID for the exact existing workspace"
fi
[ "$FAIL" -eq 0 ] || { printf '\nRESULT: E2E NOT READY\n'; exit 1; }
AUTH=(-H "apikey: $KEY" -H "Content-Type: application/json")
rpc(){ curl -sS -X POST "$BASE/rest/v1/rpc/$1" "${AUTH[@]}" -H "Authorization: Bearer $2" -d "$3"; }
rest(){ curl -sS -X "$1" "$BASE/rest/v1/$2" "${AUTH[@]}" -H "Authorization: Bearer $3" -H "Prefer: return=representation" -d "${4:-}"; }
printf '\nAvenize Production Journey\n──────────────────────────\n'
CODE=$(curl -sS -L -o /dev/null -w '%{http_code}' "$FRONTEND_URL"); [ "$CODE" = "200" ] && pass "frontend" "$FRONTEND_URL returned 200" || fail "frontend" "returned final HTTP $CODE"
for FN in subscription-management paystack-webhook paystack-verify paystack-reconcile paddle-checkout paddle-verify email-service campaign-send; do CODE=$(curl -sS -o /dev/null -w '%{http_code}' -X OPTIONS "$BASE/functions/v1/$FN" -H "apikey: $KEY"); [ "$CODE" != "404" ] && pass "edge/$FN" "deployed (HTTP $CODE)" || fail "edge/$FN" "function missing"; done

# Canonical checkout drift guard: the retired legacy endpoint is allowed to remain
# only as an inert 410 tombstone. Anything else means stale production code could
# create a second checkout path, so the journey gate must fail closed.
LEGACY_CHECKOUT_CODE=$(curl -sS -o /dev/null -w '%{http_code}' -X POST "$BASE/functions/v1/subscription-checkout" -H "apikey: $KEY" -H 'Content-Type: application/json' -d '{}' || true)
[ "$LEGACY_CHECKOUT_CODE" = "410" ] && pass "edge/subscription-checkout" "retired endpoint is inert (HTTP 410)" || fail "edge/subscription-checkout" "legacy checkout drift detected (expected HTTP 410, got ${LEGACY_CHECKOUT_CODE:-none})"
if [ -z "$EMAIL" ] || [ -z "$PASSWORD" ]; then
  STAMP=$(date +%s); EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ); EMAIL="e2e-${STAMP}@example.com"; PASSWORD="E2e!${STAMP}aZ#x"
  CREATED=$(curl -sS -X POST "$BASE/auth/v1/admin/users" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" -H "Content-Type: application/json" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\",\"email_confirm\":true,\"user_metadata\":{\"source\":\"production_e2e\"}}")
  DISPOSABLE_USER=$(printf '%s' "$CREATED" | python3 -c "import sys,json; print(json.load(sys.stdin).get('id') or '')" 2>/dev/null || true)
  [ -n "$DISPOSABLE_USER" ] && pass "auth/provision" "disposable confirmed E2E user created" || fail "auth/provision" "Admin API could not create disposable user"
else
  STAMP=$(date +%s); EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
LOGIN=$(curl -sS -X POST "$BASE/auth/v1/token?grant_type=password" "${AUTH[@]}" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
TOKEN=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token') or '')" 2>/dev/null || true)
USER_ID=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user',{}).get('id') or '')" 2>/dev/null || true)
[ -n "$TOKEN" ] && pass "auth/login" "E2E account authenticated" || fail "auth/login" "E2E account could not authenticate"
if [ -n "$TOKEN" ]; then
  if [ -n "$DISPOSABLE_USER" ]; then
    NAME="Avenize E2E ${STAMP}"; ONBOARD=$(rpc create_business_and_owner "$TOKEN" "{\"p_business_name\":\"$NAME\",\"p_industry\":\"testing\",\"p_staff_name\":\"E2E Bot\",\"p_job_title\":\"Owner\"}")
    BUSINESS_ID=$(printf '%s' "$ONBOARD" | python3 -c "import sys,json; d=json.load(sys.stdin); r=d[0] if isinstance(d,list) and d else d; print((r.get('business_id') if isinstance(r,dict) else '') or '')" 2>/dev/null || true)
    if printf '%s' "$ONBOARD" | grep -qiE 'business_id|success|created'; then pass "auth/onboarding" "new account can complete onboarding"; else fail "auth/onboarding" "onboarding failed: $(printf '%s' "$ONBOARD" | head -c 180)"; fi
  fi
  if [ -n "$DISPOSABLE_USER" ]; then
    STAFF=$(curl -sS "$BASE/rest/v1/staff?select=id,business_id,role,active,is_active,user_id&user_id=eq.${USER_ID}&limit=1" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN")
    BUSINESS_ID=$(printf '%s' "$STAFF" | python3 -c "import sys,json; rows=json.load(sys.stdin); print((rows[0].get('business_id') if rows else '') or '')" 2>/dev/null || true)
  else
    STAFF=$(curl -sS "$BASE/rest/v1/staff?select=id,business_id,role,active,is_active,user_id&user_id=eq.${USER_ID}&business_id=eq.${BUSINESS_ID}&limit=1" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN")
  fi
  ROLE=$(printf '%s' "$STAFF" | python3 -c "import sys,json; rows=json.load(sys.stdin); print((rows[0].get('role') if rows else '') or '')" 2>/dev/null || true)
  ACTIVE=$(printf '%s' "$STAFF" | python3 -c "import sys,json; rows=json.load(sys.stdin); r=rows[0] if rows else {}; print(str(r.get('is_active') if r.get('is_active') is not None else r.get('active',True)).lower())" 2>/dev/null || true)
  if [ -n "$BUSINESS_ID" ] && [ "$ACTIVE" = "true" ] && [[ "$ROLE" == "owner" || "$ROLE" == "admin" ]]; then pass "auth/membership" "active owner/admin membership resolves for the exact business"; else fail "auth/membership" "exact business membership is missing, inactive or not owner/admin"; fi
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
  IFS=',' read -r -a E2E_CURRENCIES <<< "${PRODUCTION_E2E_CURRENCIES:-NGN}"
  for CURRENCY in "${E2E_CURRENCIES[@]}"; do
    CURRENCY=$(printf '%s' "$CURRENCY" | tr '[:lower:]' '[:upper:]' | xargs)
    [ -n "$CURRENCY" ] || continue
    if [ "$CURRENCY" = "USD" ]; then
      CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/paddle-checkout" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"business_id\":\"$BUSINESS_ID\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\"}")
    else
      CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/subscription-management" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"action\":\"createCheckout\",\"business_id\":\"$BUSINESS_ID\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\",\"currency\":\"$CURRENCY\"}")
    fi
    CHECKOUT_REFERENCE=$(printf '%s' "$CHECKOUT" | python3 -c "import sys,json; print(json.load(sys.stdin).get('reference') or '')" 2>/dev/null || true)
    if [ -n "$CHECKOUT_REFERENCE" ]; then PAYMENT_REFERENCES="${PAYMENT_REFERENCES:+$PAYMENT_REFERENCES,}$CHECKOUT_REFERENCE"; fi
    if printf '%s' "$CHECKOUT" | grep -qE 'authorizationUrl|checkoutUrl' && [ -n "$CHECKOUT_REFERENCE" ]; then
      pass "payments/$CURRENCY" "canonical provider checkout initialized for exact business"
    else
      fail "payments/$CURRENCY" "canonical checkout failed: $(printf '%s' "$CHECKOUT" | head -c 180)"
    fi
  done
fi
printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ] && printf 'RESULT: E2E READY\n' && exit 0; printf 'RESULT: E2E NOT READY\n'; exit 1
