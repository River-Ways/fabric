#!/usr/bin/env bash
# verify_live_db.sh — post-apply smoke probes against the LIVE Supabase project
# using the publishable (anon) key.
#
# FAIL-CLOSED (rewritten 2026-10-16): the previous version had no exit code and
# printed `ok` for HTTP 500s, empty bodies and network errors, so a broken probe
# read as a pass. Now every probe yields a verdict and the script exits nonzero
# if ANY required probe fails OR cannot be completed. "Could not be completed"
# is never a pass.
#
# Verdicts:
#   ok        the object/column is present (or RLS correctly denies anon)
#   FAIL      the probe positively proves absence, drift, or an error status
#   ????      inconclusive — the probe could not be completed (network, 5xx,
#             unexpected body). Counted as a FAILURE for the exit code.
#   EXISTS, GRANT-REVIEW  function exists (proven by a permission error); the
#             grant surface needs review but existence is NOT in doubt.
#
# Usage:
#   export SUPABASE_ANON_KEY='sb_publishable_...'
#   scripts/verify_live_db.sh
#
# Exit: 0 only when there are zero FAIL and zero ???? verdicts.
set -u

S="${SUPABASE_URL:-https://kgsgqvatyleetyquffya.supabase.co}"
S="${S%/}"
KEY="${SUPABASE_ANON_KEY:-${SUPABASE_KEY:-}}"
MAXTIME="${PROBE_MAX_TIME:-20}"
READ_ONLY="${READ_ONLY:-0}"
[ -n "$KEY" ] || { echo "ERROR: set SUPABASE_ANON_KEY" >&2; exit 2; }

PASS=0; FAIL=0; INCONCL=0
note() { printf '%s\n' "$*"; }

# probe_table desc path absence_fragment
probe_table() {
  local desc="$1" path="$2" want="$3" code body
  local resp; resp=$(mktemp)
  code=$(curl -s --max-time "$MAXTIME" -o "$resp" -w "%{http_code}" -H "apikey: $KEY" "$S/rest/v1/$path" 2>/dev/null)
  case "$code" in 2*|3*|4*|5*) ;; *) code=000 ;; esac
  body=$(head -c 300 "$resp" | tr -d '\n'); rm -f "$resp"

  case "$code" in
    000) note "????  $desc -> unreachable (no response)"; INCONCL=$((INCONCL+1)); return ;;
    5*)  note "????  $desc -> server error [$code] $body"; INCONCL=$((INCONCL+1)); return ;;
  esac
  if printf '%s' "$body" | grep -qE "PGRST20[125]|not find the table|does not exist"; then
    note "FAIL  $desc -> [$code] $body"; FAIL=$((FAIL+1))
  elif printf '%s' "$body" | grep -q "permission denied for function"; then
    note "????  $desc -> INCONCLUSIVE (RLS primitive not executable) [$code] $body"; INCONCL=$((INCONCL+1))
  elif [ "$code" = "200" ] || [ "$code" = "206" ] || [ "$code" = "401" ] || [ "$code" = "403" ]; then
    note "ok    $desc -> [$code]"; PASS=$((PASS+1))
  else
    note "FAIL  $desc -> unexpected [$code] $body"; FAIL=$((FAIL+1))
  fi
}

rpc_body() {
  case "$1" in
    create_business_and_owner) printf '%s' '{"p_business_name":"verify-live-db probe","p_industry":"testing","p_staff_name":"probe","p_job_title":"probe"}' ;;
    business_brain|current_metrics|business_value_ledger|profitability_leakage|feature_discovery|recommend_plan|trial_assistance) printf '%s' '{"p_business_id":"00000000-0000-0000-0000-000000000000"}' ;;
    open_recommendations) printf '%s' '{"p_business_id":"00000000-0000-0000-0000-000000000000","p_limit":1}' ;;
    create_subsidiary) printf '%s' '{"p_name":"probe"}' ;;
    *) printf '%s' '{}' ;;
  esac
}

probe_rpc() {
  local desc="$1" fn="$2" code body resp
  resp=$(mktemp)
  code=$(curl -s --max-time "$MAXTIME" -o "$resp" -w "%{http_code}" -X POST -H "apikey: $KEY" -H "Content-Type: application/json" -d "$(rpc_body "$fn")" "$S/rest/v1/rpc/$fn" 2>/dev/null)
  case "$code" in 2*|3*|4*|5*) ;; *) code=000 ;; esac
  body=$(head -c 300 "$resp" | tr -d '\n'); rm -f "$resp"

  case "$code" in
    000) note "????  $desc -> unreachable (no response)"; INCONCL=$((INCONCL+1)); return ;;
    5*)  note "????  $desc -> server error [$code] $body"; INCONCL=$((INCONCL+1)); return ;;
  esac
  if printf '%s' "$body" | grep -qE '"PGRST202"'; then
    note "FAIL  $desc -> ABSENT/SIGNATURE-DRIFT [$code] $body"; FAIL=$((FAIL+1))
  elif printf '%s' "$body" | grep -qE "permission denied for function"; then
    note "EXISTS, GRANT-REVIEW  $desc -> [$code]"; PASS=$((PASS+1))
  else
    note "ok    $desc -> [$code] (exists; business/RLS outcomes expected)"; PASS=$((PASS+1))
  fi
}

note "-- tenant-identity primitive --"
probe_rpc "get_current_staff (EXECUTE grant)" "get_current_staff"

note "-- tables/columns --"
probe_table "staff.active"              "staff?select=active&limit=1"                 "does not exist"
probe_table "staff.member_kind"         "staff?select=member_kind&limit=1"            "does not exist"
probe_table "businesses.slug"           "businesses?select=slug&limit=1"              "does not exist"
probe_table "leave_requests.start_date" "leave_requests?select=start_date&limit=1"    "does not exist"
probe_table "email_campaigns"           "email_campaigns?select=id&limit=1"           "Could not find the table"
probe_table "user_workspace_selections" "user_workspace_selections?select=user_id&limit=1" "Could not find the table"
probe_table "usage_events"              "usage_events?select=id&limit=1"              "Could not find the table"
probe_table "capture_attachments"       "capture_attachments?select=id&limit=1"       "Could not find the table"
probe_table "discovery_targets"         "discovery_targets?select=id&limit=1"         "Could not find the table"
probe_table "budgets"                   "budgets?select=id&limit=1"                   "Could not find the table"
probe_table "entity_freshness"          "entity_freshness?select=id&limit=1"          "Could not find the table"
probe_table "entity_freshness_status"   "entity_freshness_status?select=id&limit=1"   "Could not find the table"

note "-- RPCs --"
if [ "$READ_ONLY" = "1" ]; then
  note "READ_ONLY=1: skipped every potentially mutating or side-effecting RPC probe."
else
  for fn in create_business_and_owner check_auth_rate_limit record_auth_failure \
            reset_auth_rate_limit log_security_event business_brain \
            can_access_module current_metrics open_recommendations \
            business_value_ledger profitability_leakage feature_discovery \
            recommend_plan trial_assistance create_subsidiary; do
    probe_rpc "$fn" "$fn"
  done
fi

note ""
note "passed: $PASS | failed: $FAIL | inconclusive: $INCONCL"
if [ "$FAIL" -eq 0 ] && [ "$INCONCL" -eq 0 ]; then
  note "RESULT: LIVE DB OK"; exit 0
fi
note "RESULT: LIVE DB NOT VERIFIED (fail=$FAIL inconclusive=$INCONCL)"
exit 1
