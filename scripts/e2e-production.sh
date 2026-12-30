#!/usr/bin/env bash
# Production gate: fail closed, provision a disposable confirmed account only
# when admin credentials are available, and clean it up on exit.
set -u
APP_URL="${APP_URL:-https://app.avenize.com/app}"
BASE="${SUPABASE_URL:-}"; KEY="${SUPABASE_KEY:-}"; SERVICE_KEY="${SUPABASE_SERVICE_ROLE_KEY:-}"
EMAIL="${E2E_EMAIL:-}"; PASSWORD="${E2E_PASSWORD:-}"; DISPOSABLE_USER=""; BUSINESS_ID=""; ONBOARD_ATTEMPTED=0; PASS=0; FAIL=0
cleanup(){
  local original_status=$?
  local cleanup_failed=0
  local http_status=""
  local delete_user=1
  local remaining=""
  local remaining_status=""
  local remaining_body=""
  trap - EXIT
  if [ -n "$DISPOSABLE_USER" ]; then
    if [ -z "$SERVICE_KEY" ] || [ -z "$BASE" ]; then
      printf 'CLEANUP FAIL: disposable E2E identity exists but admin cleanup credentials are unavailable.\n' >&2
      cleanup_failed=1
    else
      if [ -n "$BUSINESS_ID" ]; then
        http_status=$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$BASE/rest/v1/businesses?id=eq.${BUSINESS_ID}" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" -H "Prefer: return=representation" || true)
        case "$http_status" in
          200|204|404)
            remaining=$(curl -sS -w '__AVENIZE_HTTP_STATUS__%{http_code}' "$BASE/rest/v1/businesses?id=eq.${BUSINESS_ID}&select=id" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" 2>/dev/null || true)
            remaining_status="${remaining##*__AVENIZE_HTTP_STATUS__}"
            remaining_body="${remaining%__AVENIZE_HTTP_STATUS__*}"
            if [ "$remaining_status" != "200" ] || ! printf '%s' "$remaining_body" | python3 -c "import sys,json; rows=json.load(sys.stdin); raise SystemExit(0 if isinstance(rows,list) and len(rows)==0 else 1)" 2>/dev/null; then
              printf 'CLEANUP FAIL: disposable business deletion could not be independently verified; retaining its user.\n' >&2
              cleanup_failed=1
              delete_user=0
            fi
            ;;
          *) printf 'CLEANUP FAIL: disposable business deletion returned HTTP %s; retaining its user for safe recovery.\n' "${http_status:-none}" >&2; cleanup_failed=1; delete_user=0 ;;
        esac
      elif [ "$ONBOARD_ATTEMPTED" = "1" ]; then
        printf 'CLEANUP FAIL: onboarding was attempted but the disposable business ID could not be confirmed; retaining its user and requiring manual orphan check.\n' >&2
        cleanup_failed=1
        delete_user=0
      fi
      if [ "$delete_user" = "1" ]; then
        http_status=$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" || true)
        case "$http_status" in 200|204|404) ;; *) printf 'CLEANUP FAIL: disposable user deletion returned HTTP %s.\n' "${http_status:-none}" >&2; cleanup_failed=1 ;; esac
      else
        printf 'CLEANUP HOLD: disposable user %s retained because business cleanup is not verified.\n' "$DISPOSABLE_USER" >&2
      fi
    fi
  fi
  if [ "$cleanup_failed" -ne 0 ]; then
    printf 'RESULT: CLEANUP NOT VERIFIED; production E2E must remain blocked.\n' >&2
    exit 1
  fi
  exit "$original_status"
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
  EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
LOGIN=$(curl -sS -X POST "$BASE/auth/v1/token?grant_type=password" "${AUTH[@]}" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
TOKEN=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token') or '')" 2>/dev/null || true)
USER_ID=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user',{}).get('id') or '')" 2>/dev/null || true)
[ -n "$TOKEN" ] && pass "auth/login" "E2E account authenticated" || fail "auth/login" "E2E account could not authenticate"
if [ -n "$TOKEN" ]; then
  if [ -n "$DISPOSABLE_USER" ]; then
    ONBOARD_ATTEMPTED=1
    NAME="Avenize E2E ${STAMP}"; ONBOARD=$(rpc create_business_and_owner "$TOKEN" "{\"p_business_name\":\"$NAME\",\"p_industry\":\"testing\",\"p_staff_name\":\"E2E Bot\",\"p_job_title\":\"Owner\"}")
    if printf '%s' "$ONBOARD" | grep -qiE 'p_business_id|business_id|success|created'; then
      BUSINESS_ID=$(printf '%s' "$ONBOARD" | python3 -c "import sys,json; d=json.load(sys.stdin); r=d[0] if isinstance(d,list) and d else d; print((r.get('p_business_id') or r.get('business_id') or '') if isinstance(r,dict) else '')" 2>/dev/null || true)
      if [ -n "$BUSINESS_ID" ]; then
        pass "auth/onboarding" "new account created business $BUSINESS_ID"
      else
        fail "auth/onboarding" "onboarding response did not expose a verifiable business ID; disposable identity will be retained for cleanup review"
      fi
    else
      fail "auth/onboarding" "onboarding failed: $(printf '%s' "$ONBOARD" | head -c 180)"
    fi
  fi
  # Never infer a tenant from an arbitrary first membership row. Even the
  # read-only path must have one unambiguous active business context.
  STAFF=$(curl -fsS "$BASE/rest/v1/staff?select=business_id,active,is_active,user_id&user_id=eq.${USER_ID}" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" 2>/dev/null || true)
  MEMBERSHIP_RESULT=$(printf '%s' "$STAFF" | python3 scripts/resolve_e2e_tenant.py "$USER_ID" 2>/dev/null || printf 'INVALID')
  case "$MEMBERSHIP_RESULT" in
    OK:*) BUSINESS_ID="${MEMBERSHIP_RESULT#OK:}"; pass "auth/membership" "one active business membership resolves" ;;
    AMBIGUOUS) BUSINESS_ID=""; fail "auth/membership" "multiple active business memberships; explicit tenant selection required" ;;
    NONE) BUSINESS_ID=""; fail "auth/membership" "no active business membership found" ;;
    *) BUSINESS_ID=""; fail "auth/membership" "membership response was invalid or unavailable" ;;
  esac
  if [ -n "$BUSINESS_ID" ]; then
    for SPEC in "business_brain|{\"p_business_id\":\"$BUSINESS_ID\"}" "current_metrics|{\"p_business_id\":\"$BUSINESS_ID\"}" "open_recommendations|{\"p_business_id\":\"$BUSINESS_ID\",\"p_limit\":10}"; do
      FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY")
      if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi
    done
    if [ -n "$DISPOSABLE_USER" ]; then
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
  fi
  for SPEC in 'my_payment_request|{}' 'resolve_current_user_context|{}'; do FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY"); if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi; done
  if [ -n "$DISPOSABLE_USER" ]; then
  IFS=',' read -r -a E2E_CURRENCIES <<< "${PRODUCTION_E2E_CURRENCIES:-NGN}"
  for CURRENCY in "${E2E_CURRENCIES[@]}"; do
    CURRENCY=$(printf '%s' "$CURRENCY" | tr '[:lower:]' '[:upper:]' | xargs)
    [ -n "$CURRENCY" ] || continue
    CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/subscription-management" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"action\":\"createCheckout\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\",\"currency\":\"$CURRENCY\"}")
    if printf '%s' "$CHECKOUT" | grep -q 'authorizationUrl' && printf '%s' "$CHECKOUT" | grep -q 'reference'; then
      pass "payments/$CURRENCY" "canonical Paystack checkout initialized"
    else
      fail "payments/$CURRENCY" "canonical Paystack checkout failed: $(printf '%s' "$CHECKOUT" | head -c 180)"
    fi
  done
  fi
fi
printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ] && printf 'RESULT: E2E READY\n' && exit 0; printf 'RESULT: E2E NOT READY\n'; exit 1
\\n'}"
            remaining_body="${remaining%      elif [ "$ONBOARD_ATTEMPTED" = "1" ]; then
        printf 'CLEANUP FAIL: onboarding was attempted but the disposable business ID could not be confirmed; retaining its user and requiring manual orphan check.\n' >&2
        cleanup_failed=1
        delete_user=0
      fi
      if [ "$delete_user" = "1" ]; then
        http_status=$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" || true)
        case "$http_status" in 200|204|404) ;; *) printf 'CLEANUP FAIL: disposable user deletion returned HTTP %s.\n' "${http_status:-none}" >&2; cleanup_failed=1 ;; esac
      else
        printf 'CLEANUP HOLD: disposable user %s retained because business cleanup is not verified.\n' "$DISPOSABLE_USER" >&2
      fi
    fi
  fi
  if [ "$cleanup_failed" -ne 0 ]; then
    printf 'RESULT: CLEANUP NOT VERIFIED; production E2E must remain blocked.\n' >&2
    exit 1
  fi
  exit "$original_status"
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
  EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
LOGIN=$(curl -sS -X POST "$BASE/auth/v1/token?grant_type=password" "${AUTH[@]}" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
TOKEN=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token') or '')" 2>/dev/null || true)
USER_ID=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user',{}).get('id') or '')" 2>/dev/null || true)
[ -n "$TOKEN" ] && pass "auth/login" "E2E account authenticated" || fail "auth/login" "E2E account could not authenticate"
if [ -n "$TOKEN" ]; then
  if [ -n "$DISPOSABLE_USER" ]; then
    ONBOARD_ATTEMPTED=1
    NAME="Avenize E2E ${STAMP}"; ONBOARD=$(rpc create_business_and_owner "$TOKEN" "{\"p_business_name\":\"$NAME\",\"p_industry\":\"testing\",\"p_staff_name\":\"E2E Bot\",\"p_job_title\":\"Owner\"}")
    if printf '%s' "$ONBOARD" | grep -qiE 'p_business_id|business_id|success|created'; then
      BUSINESS_ID=$(printf '%s' "$ONBOARD" | python3 -c "import sys,json; d=json.load(sys.stdin); r=d[0] if isinstance(d,list) and d else d; print((r.get('p_business_id') or r.get('business_id') or '') if isinstance(r,dict) else '')" 2>/dev/null || true)
      if [ -n "$BUSINESS_ID" ]; then
        pass "auth/onboarding" "new account created business $BUSINESS_ID"
      else
        fail "auth/onboarding" "onboarding response did not expose a verifiable business ID; disposable identity will be retained for cleanup review"
      fi
    else
      fail "auth/onboarding" "onboarding failed: $(printf '%s' "$ONBOARD" | head -c 180)"
    fi
  fi
  # Never infer a tenant from an arbitrary first membership row. Even the
  # read-only path must have one unambiguous active business context.
  STAFF=$(curl -fsS "$BASE/rest/v1/staff?select=business_id,active,is_active,user_id&user_id=eq.${USER_ID}" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" 2>/dev/null || true)
  MEMBERSHIP_RESULT=$(printf '%s' "$STAFF" | python3 scripts/resolve_e2e_tenant.py "$USER_ID" 2>/dev/null || printf 'INVALID')
  case "$MEMBERSHIP_RESULT" in
    OK:*) BUSINESS_ID="${MEMBERSHIP_RESULT#OK:}"; pass "auth/membership" "one active business membership resolves" ;;
    AMBIGUOUS) BUSINESS_ID=""; fail "auth/membership" "multiple active business memberships; explicit tenant selection required" ;;
    NONE) BUSINESS_ID=""; fail "auth/membership" "no active business membership found" ;;
    *) BUSINESS_ID=""; fail "auth/membership" "membership response was invalid or unavailable" ;;
  esac
  if [ -n "$BUSINESS_ID" ]; then
    for SPEC in "business_brain|{\"p_business_id\":\"$BUSINESS_ID\"}" "current_metrics|{\"p_business_id\":\"$BUSINESS_ID\"}" "open_recommendations|{\"p_business_id\":\"$BUSINESS_ID\",\"p_limit\":10}"; do
      FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY")
      if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi
    done
    if [ -n "$DISPOSABLE_USER" ]; then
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
  fi
  for SPEC in 'my_payment_request|{}' 'resolve_current_user_context|{}'; do FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY"); if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi; done
  if [ -n "$DISPOSABLE_USER" ]; then
  IFS=',' read -r -a E2E_CURRENCIES <<< "${PRODUCTION_E2E_CURRENCIES:-NGN}"
  for CURRENCY in "${E2E_CURRENCIES[@]}"; do
    CURRENCY=$(printf '%s' "$CURRENCY" | tr '[:lower:]' '[:upper:]' | xargs)
    [ -n "$CURRENCY" ] || continue
    CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/subscription-management" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"action\":\"createCheckout\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\",\"currency\":\"$CURRENCY\"}")
    if printf '%s' "$CHECKOUT" | grep -q 'authorizationUrl' && printf '%s' "$CHECKOUT" | grep -q 'reference'; then
      pass "payments/$CURRENCY" "canonical Paystack checkout initialized"
    else
      fail "payments/$CURRENCY" "canonical Paystack checkout failed: $(printf '%s' "$CHECKOUT" | head -c 180)"
    fi
  done
  fi
fi
printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ] && printf 'RESULT: E2E READY\n' && exit 0; printf 'RESULT: E2E NOT READY\n'; exit 1
\\n'*}"
            if [ "$remaining_status" != "200" ] || ! printf '%s' "$remaining_body" | python3 -c "import sys,json; rows=json.load(sys.stdin); raise SystemExit(0 if isinstance(rows,list) and len(rows)==0 else 1)" 2>/dev/null; then
              printf 'CLEANUP FAIL: disposable business deletion could not be independently verified; retaining its user.\\n' >&2
              cleanup_failed=1
              delete_user=0
            fi
            ;;
          *) printf 'CLEANUP FAIL: disposable business deletion returned HTTP %s; retaining its user for safe recovery.\\n' "${http_status:-none}" >&2; cleanup_failed=1; delete_user=0 ;;
        esac
      elif [ "$ONBOARD_ATTEMPTED" = "1" ]; then
        printf 'CLEANUP FAIL: onboarding was attempted but the disposable business ID could not be confirmed; retaining its user and requiring manual orphan check.\n' >&2
        cleanup_failed=1
        delete_user=0
      fi
      if [ "$delete_user" = "1" ]; then
        http_status=$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$BASE/auth/v1/admin/users/$DISPOSABLE_USER" -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" || true)
        case "$http_status" in 200|204|404) ;; *) printf 'CLEANUP FAIL: disposable user deletion returned HTTP %s.\n' "${http_status:-none}" >&2; cleanup_failed=1 ;; esac
      else
        printf 'CLEANUP HOLD: disposable user %s retained because business cleanup is not verified.\n' "$DISPOSABLE_USER" >&2
      fi
    fi
  fi
  if [ "$cleanup_failed" -ne 0 ]; then
    printf 'RESULT: CLEANUP NOT VERIFIED; production E2E must remain blocked.\n' >&2
    exit 1
  fi
  exit "$original_status"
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
  EVENT_TIME=$(date -u +%Y-%m-%dT%H:%M:%SZ)
fi
LOGIN=$(curl -sS -X POST "$BASE/auth/v1/token?grant_type=password" "${AUTH[@]}" -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}")
TOKEN=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('access_token') or '')" 2>/dev/null || true)
USER_ID=$(printf '%s' "$LOGIN" | python3 -c "import sys,json; print(json.load(sys.stdin).get('user',{}).get('id') or '')" 2>/dev/null || true)
[ -n "$TOKEN" ] && pass "auth/login" "E2E account authenticated" || fail "auth/login" "E2E account could not authenticate"
if [ -n "$TOKEN" ]; then
  if [ -n "$DISPOSABLE_USER" ]; then
    ONBOARD_ATTEMPTED=1
    NAME="Avenize E2E ${STAMP}"; ONBOARD=$(rpc create_business_and_owner "$TOKEN" "{\"p_business_name\":\"$NAME\",\"p_industry\":\"testing\",\"p_staff_name\":\"E2E Bot\",\"p_job_title\":\"Owner\"}")
    if printf '%s' "$ONBOARD" | grep -qiE 'p_business_id|business_id|success|created'; then
      BUSINESS_ID=$(printf '%s' "$ONBOARD" | python3 -c "import sys,json; d=json.load(sys.stdin); r=d[0] if isinstance(d,list) and d else d; print((r.get('p_business_id') or r.get('business_id') or '') if isinstance(r,dict) else '')" 2>/dev/null || true)
      if [ -n "$BUSINESS_ID" ]; then
        pass "auth/onboarding" "new account created business $BUSINESS_ID"
      else
        fail "auth/onboarding" "onboarding response did not expose a verifiable business ID; disposable identity will be retained for cleanup review"
      fi
    else
      fail "auth/onboarding" "onboarding failed: $(printf '%s' "$ONBOARD" | head -c 180)"
    fi
  fi
  # Never infer a tenant from an arbitrary first membership row. Even the
  # read-only path must have one unambiguous active business context.
  STAFF=$(curl -fsS "$BASE/rest/v1/staff?select=business_id,active,is_active,user_id&user_id=eq.${USER_ID}" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" 2>/dev/null || true)
  MEMBERSHIP_RESULT=$(printf '%s' "$STAFF" | python3 scripts/resolve_e2e_tenant.py "$USER_ID" 2>/dev/null || printf 'INVALID')
  case "$MEMBERSHIP_RESULT" in
    OK:*) BUSINESS_ID="${MEMBERSHIP_RESULT#OK:}"; pass "auth/membership" "one active business membership resolves" ;;
    AMBIGUOUS) BUSINESS_ID=""; fail "auth/membership" "multiple active business memberships; explicit tenant selection required" ;;
    NONE) BUSINESS_ID=""; fail "auth/membership" "no active business membership found" ;;
    *) BUSINESS_ID=""; fail "auth/membership" "membership response was invalid or unavailable" ;;
  esac
  if [ -n "$BUSINESS_ID" ]; then
    for SPEC in "business_brain|{\"p_business_id\":\"$BUSINESS_ID\"}" "current_metrics|{\"p_business_id\":\"$BUSINESS_ID\"}" "open_recommendations|{\"p_business_id\":\"$BUSINESS_ID\",\"p_limit\":10}"; do
      FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY")
      if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi
    done
    if [ -n "$DISPOSABLE_USER" ]; then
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
  fi
  for SPEC in 'my_payment_request|{}' 'resolve_current_user_context|{}'; do FN="${SPEC%%|*}"; BODY="${SPEC#*|}"; RESP=$(rpc "$FN" "$TOKEN" "$BODY"); if printf '%s' "$RESP" | grep -qiE 'schema cache|PGRST202|does not exist|function .* does not exist'; then fail "rpc/$FN" "missing or argument mismatch"; else pass "rpc/$FN" "callable for authenticated member"; fi; done
  if [ -n "$DISPOSABLE_USER" ]; then
  IFS=',' read -r -a E2E_CURRENCIES <<< "${PRODUCTION_E2E_CURRENCIES:-NGN}"
  for CURRENCY in "${E2E_CURRENCIES[@]}"; do
    CURRENCY=$(printf '%s' "$CURRENCY" | tr '[:lower:]' '[:upper:]' | xargs)
    [ -n "$CURRENCY" ] || continue
    CHECKOUT=$(curl -sS -X POST "$BASE/functions/v1/subscription-management" -H "apikey: $KEY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "{\"action\":\"createCheckout\",\"planCode\":\"starter\",\"billingCycle\":\"monthly\",\"currency\":\"$CURRENCY\"}")
    if printf '%s' "$CHECKOUT" | grep -q 'authorizationUrl' && printf '%s' "$CHECKOUT" | grep -q 'reference'; then
      pass "payments/$CURRENCY" "canonical Paystack checkout initialized"
    else
      fail "payments/$CURRENCY" "canonical Paystack checkout failed: $(printf '%s' "$CHECKOUT" | head -c 180)"
    fi
  done
  fi
fi
printf '\nPASS=%s FAIL=%s\n' "$PASS" "$FAIL"; [ "$FAIL" -eq 0 ] && printf 'RESULT: E2E READY\n' && exit 0; printf 'RESULT: E2E NOT READY\n'; exit 1
