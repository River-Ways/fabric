#!/usr/bin/env bash
# ============================================================
# Customer One — Supabase-layer acceptance (GoTrue + PostgREST)
# ============================================================
# PREPARED, NOT YET RUN. This is the layer above the PostgreSQL suite:
# it exercises the HTTP surface a real customer touches.
#
#   ALLOW_SUPABASE_TARGET=1 \
#   SUPABASE_URL=https://<ref>.supabase.co \
#   SUPABASE_ANON_KEY=<publishable> \
#   bash scripts/supabase-layer-acceptance.sh
#
# Rules:
#   * never run against production - the opt-in exists to force that decision;
#   * anon key only: a customer journey must not need service-role;
#   * anything this script cannot observe is SKIP with a reason, never PASS.
# ============================================================
set -uo pipefail

: "${ALLOW_SUPABASE_TARGET:?set ALLOW_SUPABASE_TARGET=1 to confirm this target is disposable}"
: "${SUPABASE_URL:?SUPABASE_URL required}"
: "${SUPABASE_ANON_KEY:?SUPABASE_ANON_KEY required}"

[[ "$SUPABASE_URL" == https://* ]] || { echo "REFUSING: SUPABASE_URL must be https"; exit 2; }

PASS=0; FAIL=0; SKIP=0
pass() { PASS=$((PASS+1)); echo "  PASS  $1"; }
fail() { FAIL=$((FAIL+1)); echo "  FAIL  $1 -- $2"; }
skip() { SKIP=$((SKIP+1)); echo "  SKIP  $1 -- $2"; }

# http METHOD PATH [JSON] [TOKEN] -> sets STATUS and BODY
http() {
  local method=$1 path=$2 data=${3:-} token=${4:-$SUPABASE_ANON_KEY}
  local out
  out=$(curl -sS -o /tmp/sb_body.$$ -w '%{http_code}' -X "$method" \
    "$SUPABASE_URL$path" \
    -H "apikey: $SUPABASE_ANON_KEY" \
    -H "Authorization: Bearer $token" \
    -H "Content-Type: application/json" \
    ${data:+--data "$data"} 2>/dev/null)
  STATUS="$out"; BODY=$(cat /tmp/sb_body.$$ 2>/dev/null); rm -f /tmp/sb_body.$$
}

json() { python3 -c "import sys,json;d=json.load(sys.stdin);print(eval(sys.argv[1]))" "$1" 2>/dev/null; }

STAMP=$(date +%s)
EMAIL_A="co-a-$STAMP@example.test"
EMAIL_B="co-b-$STAMP@example.test"
PASSWORD="Co-Journey-$STAMP-aA1!"

echo "== GoTrue =="
http GET /auth/v1/health
[[ "$STATUS" == "200" ]] && pass "auth health" || fail "auth health" "status $STATUS"

echo "== signup (A) =="
http POST /auth/v1/signup "{\"email\":\"$EMAIL_A\",\"password\":\"$PASSWORD\"}"
if [[ "$STATUS" == "200" ]]; then
  if [[ -n "$(printf '%s' "$BODY" | json "d.get('access_token') or ''")" ]]; then
    pass "signup returns a session"
  else
    skip "signup returns a session" "project requires email confirmation; supply a confirmed disposable user"
  fi
else
  fail "signup" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"
fi

echo "== signin (A) =="
http POST "/auth/v1/token?grant_type=password" "{\"email\":\"$EMAIL_A\",\"password\":\"$PASSWORD\"}"
TOKEN_A=$(printf '%s' "$BODY" | json "d.get('access_token') or ''")
[[ -n "$TOKEN_A" ]] && pass "signin returns a JWT" || fail "signin returns a JWT" "status $STATUS"
[[ -z "$TOKEN_A" ]] && { echo; echo "RESULT: PASS=$PASS FAIL=$FAIL SKIP=$SKIP (aborted: no JWT)"; exit 1; }

echo "== business creation (RPC) =="
http POST /rest/v1/rpc/create_business_and_owner \
  "{\"p_business_name\":\"Co Journey $STAMP\",\"p_industry\":\"technology\",\"p_staff_name\":\"Owner A\",\"p_job_title\":\"Owner\"}" "$TOKEN_A"
[[ "$STATUS" == "200" || "$STATUS" == "201" ]] && pass "create_business_and_owner" || fail "create_business_and_owner" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"

http GET "/rest/v1/staff?select=business_id,role" "" "$TOKEN_A"
BIZ=$(printf '%s' "$BODY" | json "d[0]['business_id'] if isinstance(d,list) and d else ''")
[[ -n "$BIZ" ]] && pass "owner membership row visible to its owner" || fail "owner membership row" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"

echo "== invitation =="
http POST /rest/v1/rpc/create_invite "{\"p_email\":\"$EMAIL_B\",\"p_role\":\"staff\",\"p_member_kind\":\"staff\",\"p_business_id\":\"$BIZ\",\"p_expires_days\":7}" "$TOKEN_A"
TOKEN_INV=$(printf '%s' "$BODY" | json "d[0]['p_token'] if isinstance(d,list) and d else ''")
[[ -n "$TOKEN_INV" ]] && pass "create_invite returns a token" || fail "create_invite" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"

echo "== invitee (B) =="
http POST /auth/v1/signup "{\"email\":\"$EMAIL_B\",\"password\":\"$PASSWORD\"}"
http POST "/auth/v1/token?grant_type=password" "{\"email\":\"$EMAIL_B\",\"password\":\"$PASSWORD\"}"
TOKEN_B=$(printf '%s' "$BODY" | json "d.get('access_token') or ''")
[[ -n "$TOKEN_B" ]] || skip "invitee signin" "email confirmation required; cannot reach acceptance over HTTP"

if [[ -n "$TOKEN_B" && -n "$TOKEN_INV" ]]; then
  http POST /rest/v1/rpc/accept_invite "{\"p_token\":\"$TOKEN_INV\",\"p_staff_name\":\"Invitee B\"}" "$TOKEN_B"
  [[ "$STATUS" == "200" || "$STATUS" == "201" ]] && pass "accept_invite" || fail "accept_invite" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"

  http POST /rest/v1/rpc/accept_invite "{\"p_token\":\"$TOKEN_INV\",\"p_staff_name\":\"Invitee B\"}" "$TOKEN_B"
  [[ "$STATUS" != "200" && "$STATUS" != "201" ]] && pass "reuse rejected over HTTP ($STATUS)" || fail "reuse rejected over HTTP" "second accept succeeded"

  echo "== cross-tenant (RLS over PostgREST) =="
  http GET "/rest/v1/staff?select=id&business_id=neq.$BIZ" "" "$TOKEN_B"
  N=$(printf '%s' "$BODY" | json "len(d) if isinstance(d,list) else -1")
  [[ "$N" == "0" ]] && pass "cross-tenant staff read returns 0 rows" || fail "cross-tenant staff read" "returned $N rows"
fi

echo "== HTTP error mapping =="
http POST /rest/v1/rpc/definitely_not_a_function "{}" "$TOKEN_A"
if [[ "$STATUS" == "404" ]] && printf '%s' "$BODY" | grep -q "PGRST202"; then
  pass "missing RPC maps to PGRST202/404"
else
  fail "missing RPC maps to PGRST202/404" "status $STATUS: $(printf '%s' "$BODY" | head -c 160)"
fi

echo "== cannot be observed at this layer =="
skip "invitation token survives frontend sign-in" "SPA route behaviour; proven by unit tests + browser test, not HTTP"
skip "email delivery and confirmation" "needs a mailbox or provider dashboard; not an HTTP assertion"
skip "expired invitation over HTTP" "requires moving expires_at; not reachable with the anon key by design"

echo
echo "RESULT: PASS=$PASS FAIL=$FAIL SKIP=$SKIP"
[[ $FAIL -eq 0 ]] && echo "SUPABASE LAYER: no failures (SKIPs are unproven, not passed)" || echo "SUPABASE LAYER: FAILURES PRESENT"
exit $(( FAIL > 0 ? 1 : 0 ))
