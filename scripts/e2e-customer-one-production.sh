#!/usr/bin/env bash
# Customer One production-path probe.
#
# This script creates only disposable accounts/businesses, exercises the owner
# -> manager invitation -> contact -> deal -> invoice journey, verifies a
# base-staff denial control and tenant isolation, then deletes only the
# businesses/users created by this run.
#
# It is intentionally opt-in. Never run against production without the
# explicit CUSTOMER_ONE_PRODUCTION_E2E=1 flag and the owner's approval.

set -Eeuo pipefail

PASS=0
FAIL=0
BASE="\${SUPABASE_URL:-}"
BASE="\${BASE%/}"
APP_URL="\${APP_URL:-https://app.avenize.com}"
KEY="\${SUPABASE_ANON_KEY:-\${SUPABASE_KEY:-}}"
SERVICE_KEY="\${SUPABASE_SERVICE_ROLE_KEY:-}"
EXPECTED_PROJECT_REF="kgsgqvatyleetyquffya"
STAMP="$(date +%s)-$RANDOM"

declare -a USER_IDS=()
declare -a BUSINESS_IDS=()

pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1"; }
die() { fail "$1"; exit 1; }

json_field() {
  python3 -c 'import json,sys; x=json.load(sys.stdin); x=x[0] if isinstance(x,list) and x else x; v=x.get(sys.argv[1]) if isinstance(x,dict) else None; print("" if v is None else (str(v).lower() if isinstance(v,bool) else str(v)))' "$2" <<<"$1"
}

json_empty_array() {
  python3 -c 'import json,sys; x=json.load(sys.stdin); print("true" if isinstance(x,list) and not x else "false")' <<<"$1"
}

split_response() {
  local response="$1"
  HTTP_STATUS="\${response##*$'\n'}"
  HTTP_BODY="\${response%$'\n'*}"
}

request() {
  local method="$1" url="$2" token="$3" body="\${4:-}" api_key="\${5:-$KEY}"
  local args=(--silent --show-error --write-out $'\n%{http_code}' -X "$method" "$url"
    -H "apikey: $api_key" -H "Authorization: Bearer $token")
  if [[ "$method" != "GET" && "$method" != "DELETE" ]]; then
    args+=(-H "Content-Type: application/json")
    [[ -n "$body" ]] && args+=(-d "$body")
  fi
  curl "\${args[@]}" || printf '\n000'
}

rpc() {
  local name="$1" token="$2" body="$3"
  request POST "$BASE/rest/v1/rpc/$name" "$token" "$body"
}

rest_post() {
  local table="$1" token="$2" body="$3"
  curl --silent --show-error --write-out 

rest_get() {
  local path="$1" token="$2"
  request GET "$BASE/rest/v1/$path" "$token" "" "$KEY"
}

service_delete() {
  local path="$1"
  request DELETE "$BASE/rest/v1/$path" "$SERVICE_KEY" "" "$SERVICE_KEY" >/dev/null
}

register_user() {
  [[ -n "$1" ]] && USER_IDS+=("$1")
}

register_business() {
  [[ -n "$1" ]] && BUSINESS_IDS+=("$1")
}

create_auth_user() {
  local email="$1" password="$2" full_name="$3" response
  response="$(request POST "$BASE/auth/v1/admin/users" "$SERVICE_KEY" \
    "{\"email\":\"$email\",\"password\":\"$password\",\"email_confirm\":true,\"user_metadata\":{\"full_name\":\"$full_name\",\"source\":\"customer_one_e2e\"}}" "$SERVICE_KEY")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" || "$HTTP_STATUS" == "201" ]] || die "Could not provision disposable auth user (HTTP $HTTP_STATUS)"
  CREATED_USER_ID="$(json_field "$HTTP_BODY" id)"
  [[ -n "$CREATED_USER_ID" ]] || die "Auth user creation returned no user ID"
  register_user "$CREATED_USER_ID"
}

login_user() {
  local email="$1" password="$2" response
  response="$(request POST "$BASE/auth/v1/token?grant_type=password" "$KEY" \
    "{\"email\":\"$email\",\"password\":\"$password\"}" "$KEY")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Login failed for disposable test identity (HTTP $HTTP_STATUS)"
  ACCESS_TOKEN="$(json_field "$HTTP_BODY" access_token)"
  AUTH_USER_ID="$(json_field "$HTTP_BODY" user_id)"
  [[ -n "$ACCESS_TOKEN" ]] || die "Login returned no access token"
}

create_business() {
  local token="$1" name="$2" response
  response="$(rpc create_business_and_owner "$token" \
    "{\"p_business_name\":\"$name\",\"p_industry\":\"professional_services\",\"p_staff_name\":\"Customer One E2E Owner\",\"p_job_title\":\"Owner\"}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Business creation failed (HTTP $HTTP_STATUS)"
  CREATED_BUSINESS_ID="$(json_field "$HTTP_BODY" p_business_id)"
  CREATED_STAFF_ID="$(json_field "$HTTP_BODY" p_staff_id)"
  [[ -n "$CREATED_BUSINESS_ID" && -n "$CREATED_STAFF_ID" ]] || die "Business creation returned incomplete membership data"
  register_business "$CREATED_BUSINESS_ID"
}

create_invite() {
  local token="$1" email="$2" role="$3" full_name="$4" business_id="$5" response
  response="$(rpc create_invite "$token" \
    "{\"p_email\":\"$email\",\"p_role\":\"$role\",\"p_member_kind\":\"staff\",\"p_business_id\":\"$business_id\",\"p_expires_days\":7}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Could not create $role invitation (HTTP $HTTP_STATUS)"
  INVITE_TOKEN="$(json_field "$HTTP_BODY" p_token)"
  SEAT_AVAILABLE="$(json_field "$HTTP_BODY" p_seat_available)"
  [[ -n "$INVITE_TOKEN" ]] || die "$role invitation returned no token"
  [[ "$SEAT_AVAILABLE" == "true" ]] || die "No free team seat available for $role; Customer One path must not trigger payment"
}

accept_invite() {
  local token="$1" invite_token="$2" full_name="$3" response
  response="$(rpc accept_invite "$token" \
    "{\"p_token\":\"$invite_token\",\"p_staff_name\":\"$full_name\"}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Invitation acceptance failed (HTTP $HTTP_STATUS)"
  ACCEPTED_STAFF_ID="$(json_field "$HTTP_BODY" p_staff_id)"
  ACCEPTED_BUSINESS_ID="$(json_field "$HTTP_BODY" p_business_id)"
  ACCEPTED_ROLE="$(json_field "$HTTP_BODY" p_role)"
  [[ -n "$ACCEPTED_STAFF_ID" && -n "$ACCEPTED_BUSINESS_ID" && -n "$ACCEPTED_ROLE" ]] || die "Invitation acceptance returned incomplete membership data"
}

cleanup() {
  local business_id metadata organization_id user_id
  [[ -n "$SERVICE_KEY" && -n "$BASE" ]] || return 0
  printf 'CLEANUP: removing only this run’s disposable businesses and users\n'
  for business_id in "\${BUSINESS_IDS[@]:-}"; do
    [[ -n "$business_id" ]] || continue
    metadata="$(request GET "$BASE/rest/v1/businesses?id=eq.$business_id&select=organization_id" "$SERVICE_KEY" "" "$SERVICE_KEY")"
    split_response "$metadata"
    organization_id="$(json_field "$HTTP_BODY" organization_id)"
    service_delete "businesses?id=eq.$business_id"
    if [[ -n "$organization_id" ]]; then
      # The business FK restricts organization deletion; delete the business first.
      service_delete "organizations?id=eq.$organization_id"
    fi
  done
  for user_id in "\${USER_IDS[@]:-}"; do
    [[ -n "$user_id" ]] || continue
    request DELETE "$BASE/auth/v1/admin/users/$user_id" "$SERVICE_KEY" "" "$SERVICE_KEY" >/dev/null || true
  done
}

trap cleanup EXIT

[[ "\${CUSTOMER_ONE_PRODUCTION_E2E:-0}" == "1" ]] || die "Refusing to write production data. Set CUSTOMER_ONE_PRODUCTION_E2E=1 only after explicit approval."
[[ -n "$BASE" && -n "$KEY" && -n "$SERVICE_KEY" ]] || die "SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are required."
[[ "$BASE" == *"$EXPECTED_PROJECT_REF.supabase.co" ]] || die "Supabase URL is not the expected production project."
[[ "$APP_URL" == "https://app.avenize.com" || "$APP_URL" == "https://app.avenize.com/" ]] || die "APP_URL must be the production app origin."

APP_STATUS="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' "$APP_URL" || true)"
[[ "$APP_STATUS" == "200" ]] && pass "Production app responds HTTP 200" || die "Production app returned HTTP $APP_STATUS"

# Fresh, disposable identities: owner, invited manager, invited base staff,
# and a second owner used only for tenant-isolation assertions.
OWNER_EMAIL="customer-one-owner-$STAMP@example.com"
MANAGER_EMAIL="customer-one-manager-$STAMP@example.com"
STAFF_EMAIL="customer-one-staff-$STAMP@example.com"
OTHER_OWNER_EMAIL="customer-one-other-owner-$STAMP@example.com"
OWNER_PASSWORD="E2e!$STAMP-owner#A"
MANAGER_PASSWORD="E2e!$STAMP-manager#B"
STAFF_PASSWORD="E2e!$STAMP-staff#C"
OTHER_OWNER_PASSWORD="E2e!$STAMP-other#D"

create_auth_user "$OWNER_EMAIL" "$OWNER_PASSWORD" "Customer One E2E Owner"
OWNER_USER_ID="$CREATED_USER_ID"
login_user "$OWNER_EMAIL" "$OWNER_PASSWORD"
OWNER_TOKEN="$ACCESS_TOKEN"
create_business "$OWNER_TOKEN" "Customer One E2E $STAMP"
BUSINESS_ID="$CREATED_BUSINESS_ID"
OWNER_STAFF_ID="$CREATED_STAFF_ID"
pass "Owner signs in and creates a fresh business"

create_invite "$OWNER_TOKEN" "$MANAGER_EMAIL" "manager" "Customer One E2E Manager" "$BUSINESS_ID"
MANAGER_INVITE_TOKEN="$INVITE_TOKEN"
create_auth_user "$MANAGER_EMAIL" "$MANAGER_PASSWORD" "Customer One E2E Manager"
login_user "$MANAGER_EMAIL" "$MANAGER_PASSWORD"
MANAGER_TOKEN="$ACCESS_TOKEN"
accept_invite "$MANAGER_TOKEN" "$MANAGER_INVITE_TOKEN" "Customer One E2E Manager"
MANAGER_STAFF_ID="$ACCEPTED_STAFF_ID"
[[ "$ACCEPTED_BUSINESS_ID" == "$BUSINESS_ID" && "$ACCEPTED_ROLE" == "manager" ]] || die "Manager accepted the invitation with the wrong business or role"
pass "Owner invites manager; manager signs in and accepts the invitation"

CONTACT_RESPONSE="$(rest_post contacts "$MANAGER_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"full_name\":\"Customer One Contact $STAMP\",\"email\":\"customer-one-contact-$STAMP@example.com\"}")"
split_response "$CONTACT_RESPONSE"
[[ "$HTTP_STATUS" == "201" ]] || die "Manager could not create contact (HTTP $HTTP_STATUS): $HTTP_BODY"
CONTACT_ID="$(json_field "$HTTP_BODY" id)"
[[ -n "$CONTACT_ID" ]] || die "Contact insert returned no ID"
pass "Manager creates a contact"

DEAL_RESPONSE="$(rest_post deals "$MANAGER_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"Customer One Deal $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":100000,\"probability\":50}")"
split_response "$DEAL_RESPONSE"
[[ "$HTTP_STATUS" == "201" ]] || die "Manager could not create linked deal (HTTP $HTTP_STATUS): $HTTP_BODY"
DEAL_ID="$(json_field "$HTTP_BODY" id)"
[[ -n "$DEAL_ID" ]] || die "Deal insert returned no ID"
pass "Manager creates a deal linked to the contact"

INVOICE_RESPONSE="$(rpc create_invoice_with_deal "$MANAGER_TOKEN" \
  "{\"p_client_name\":\"Customer One Contact $STAMP\",\"p_items\":[{\"description\":\"Customer One service\",\"quantity\":1,\"unit_price\":100000}],\"p_staff_id\":\"$MANAGER_STAFF_ID\",\"p_business_id\":\"$BUSINESS_ID\",\"p_deal_id\":\"$DEAL_ID\"}")"
split_response "$INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" ]] || die "Manager invoice RPC failed (HTTP $HTTP_STATUS): $HTTP_BODY"
[[ "$(json_field "$HTTP_BODY" ok)" == "true" ]] || die "Manager invoice creation rejected: $HTTP_BODY"
INVOICE_ID="$(json_field "$HTTP_BODY" invoice_id)"
[[ -n "$INVOICE_ID" ]] || die "Invoice RPC returned no invoice ID"
INVOICE_READ="$(rest_get "invoices?id=eq.$INVOICE_ID&select=id,business_id,deal_id" "$MANAGER_TOKEN")"
split_response "$INVOICE_READ"
[[ "$HTTP_STATUS" == "200" ]] || die "Manager could not read the created invoice"
[[ "$(json_field "$HTTP_BODY" deal_id)" == "$DEAL_ID" ]] || die "Invoice did not persist its deal relationship"
pass "Manager raises an invoice linked to the deal"

# Base staff is intentionally view-only for contact/deal/invoice creation.
create_invite "$MANAGER_TOKEN" "$STAFF_EMAIL" "staff" "Customer One E2E Staff" "$BUSINESS_ID"
STAFF_INVITE_TOKEN="$INVITE_TOKEN"
create_auth_user "$STAFF_EMAIL" "$STAFF_PASSWORD" "Customer One E2E Staff"
login_user "$STAFF_EMAIL" "$STAFF_PASSWORD"
STAFF_TOKEN="$ACCESS_TOKEN"
accept_invite "$STAFF_TOKEN" "$STAFF_INVITE_TOKEN" "Customer One E2E Staff"
STAFF_STAFF_ID="$ACCEPTED_STAFF_ID"
[[ "$ACCEPTED_BUSINESS_ID" == "$BUSINESS_ID" && "$ACCEPTED_ROLE" == "staff" ]] || die "Base staff accepted the invitation with the wrong business or role"

STAFF_CONTACT_RESPONSE="$(rest_post contacts "$STAFF_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"full_name\":\"Must Be Denied $STAMP\",\"email\":\"must-be-denied-$STAMP@example.com\"}")"
split_response "$STAFF_CONTACT_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Base staff unexpectedly created a contact (HTTP $HTTP_STATUS)"
STAFF_DEAL_RESPONSE="$(rest_post deals "$STAFF_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"Must Be Denied $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":1,\"probability\":1}")"
split_response "$STAFF_DEAL_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Base staff unexpectedly created a deal (HTTP $HTTP_STATUS)"
STAFF_INVOICE_RESPONSE="$(rpc create_invoice "$STAFF_TOKEN" \
  "{\"p_client_name\":\"Must Be Denied\",\"p_items\":[{\"description\":\"Denied\",\"quantity\":1,\"unit_price\":1}],\"p_staff_id\":\"$STAFF_STAFF_ID\",\"p_business_id\":\"$BUSINESS_ID\"}")"
split_response "$STAFF_INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" && "$(json_field "$HTTP_BODY" error)" == "NOT_AUTHORIZED" ]] || die "Base staff invoice denial control did not return NOT_AUTHORIZED: $HTTP_BODY"
pass "Base staff can sign in but cannot create contacts, deals or invoices"

# A second business must not be able to read the first business’s records or
# attach its contact/deal to a new record.
create_auth_user "$OTHER_OWNER_EMAIL" "$OTHER_OWNER_PASSWORD" "Customer One E2E Other Owner"
login_user "$OTHER_OWNER_EMAIL" "$OTHER_OWNER_PASSWORD"
OTHER_OWNER_TOKEN="$ACCESS_TOKEN"
create_business "$OTHER_OWNER_TOKEN" "Customer One Isolation E2E $STAMP"
OTHER_BUSINESS_ID="$CREATED_BUSINESS_ID"
pass "Second owner creates an isolated business"

for resource_id in "$CONTACT_ID" "$DEAL_ID" "$INVOICE_ID"; do
  case "$resource_id" in
    "$CONTACT_ID") table="contacts" ;;
    "$DEAL_ID") table="deals" ;;
    "$INVOICE_ID") table="invoices" ;;
  esac
  READ_RESPONSE="$(rest_get "$table?id=eq.$resource_id&select=id" "$OTHER_OWNER_TOKEN")"
  split_response "$READ_RESPONSE"
  [[ "$HTTP_STATUS" == "200" && "$(json_empty_array "$HTTP_BODY")" == "true" ]] || die "Second business could read first business $table data"
done

CROSS_DEAL_RESPONSE="$(rest_post deals "$OTHER_OWNER_TOKEN" \
  "{\"business_id\":\"$OTHER_BUSINESS_ID\",\"title\":\"Cross Tenant Must Fail $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":1,\"probability\":1}")"
split_response "$CROSS_DEAL_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Second business linked a deal to another business’s contact"
CROSS_INVOICE_RESPONSE="$(rpc create_invoice_with_deal "$OTHER_OWNER_TOKEN" \
  "{\"p_client_name\":\"Cross Tenant\",\"p_items\":[{\"description\":\"Must fail\",\"quantity\":1,\"unit_price\":1}],\"p_staff_id\":\"$CREATED_STAFF_ID\",\"p_business_id\":\"$OTHER_BUSINESS_ID\",\"p_deal_id\":\"$DEAL_ID\"}")"
split_response "$CROSS_INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" && "$(json_field "$HTTP_BODY" error)" == "DEAL_NOT_IN_BUSINESS" ]] || die "Cross-business invoice deal link was not rejected: $HTTP_BODY"
pass "Tenant isolation holds for contact, deal and invoice records"

printf '\nCustomer One production-path result: %s passed, %s failed\n' "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]] || exit 1
\\n%{http_code}' -X POST "$BASE/rest/v1/$table" \\
    -H "apikey: $KEY" -H "Authorization: Bearer $token" \\
    -H "Content-Type: application/json" -H "Prefer: return=representation" \\
    -d "$body" || printf '\\n000'
}

rest_get() {
  local path="$1" token="$2"
  request GET "$BASE/rest/v1/$path" "$token" "" "$KEY"
}

service_delete() {
  local path="$1"
  request DELETE "$BASE/rest/v1/$path" "$SERVICE_KEY" "" "$SERVICE_KEY" >/dev/null
}

register_user() {
  [[ -n "$1" ]] && USER_IDS+=("$1")
}

register_business() {
  [[ -n "$1" ]] && BUSINESS_IDS+=("$1")
}

create_auth_user() {
  local email="$1" password="$2" full_name="$3" response
  response="$(request POST "$BASE/auth/v1/admin/users" "$SERVICE_KEY" \
    "{\"email\":\"$email\",\"password\":\"$password\",\"email_confirm\":true,\"user_metadata\":{\"full_name\":\"$full_name\",\"source\":\"customer_one_e2e\"}}" "$SERVICE_KEY")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" || "$HTTP_STATUS" == "201" ]] || die "Could not provision disposable auth user (HTTP $HTTP_STATUS)"
  CREATED_USER_ID="$(json_field "$HTTP_BODY" id)"
  [[ -n "$CREATED_USER_ID" ]] || die "Auth user creation returned no user ID"
  register_user "$CREATED_USER_ID"
}

login_user() {
  local email="$1" password="$2" response
  response="$(request POST "$BASE/auth/v1/token?grant_type=password" "$KEY" \
    "{\"email\":\"$email\",\"password\":\"$password\"}" "$KEY")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Login failed for disposable test identity (HTTP $HTTP_STATUS)"
  ACCESS_TOKEN="$(json_field "$HTTP_BODY" access_token)"
  AUTH_USER_ID="$(json_field "$HTTP_BODY" user_id)"
  [[ -n "$ACCESS_TOKEN" ]] || die "Login returned no access token"
}

create_business() {
  local token="$1" name="$2" response
  response="$(rpc create_business_and_owner "$token" \
    "{\"p_business_name\":\"$name\",\"p_industry\":\"professional_services\",\"p_staff_name\":\"Customer One E2E Owner\",\"p_job_title\":\"Owner\"}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Business creation failed (HTTP $HTTP_STATUS)"
  CREATED_BUSINESS_ID="$(json_field "$HTTP_BODY" p_business_id)"
  CREATED_STAFF_ID="$(json_field "$HTTP_BODY" p_staff_id)"
  [[ -n "$CREATED_BUSINESS_ID" && -n "$CREATED_STAFF_ID" ]] || die "Business creation returned incomplete membership data"
  register_business "$CREATED_BUSINESS_ID"
}

create_invite() {
  local token="$1" email="$2" role="$3" full_name="$4" business_id="$5" response
  response="$(rpc create_invite "$token" \
    "{\"p_email\":\"$email\",\"p_role\":\"$role\",\"p_member_kind\":\"staff\",\"p_business_id\":\"$business_id\",\"p_expires_days\":7}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Could not create $role invitation (HTTP $HTTP_STATUS)"
  INVITE_TOKEN="$(json_field "$HTTP_BODY" p_token)"
  SEAT_AVAILABLE="$(json_field "$HTTP_BODY" p_seat_available)"
  [[ -n "$INVITE_TOKEN" ]] || die "$role invitation returned no token"
  [[ "$SEAT_AVAILABLE" == "true" ]] || die "No free team seat available for $role; Customer One path must not trigger payment"
}

accept_invite() {
  local token="$1" invite_token="$2" full_name="$3" response
  response="$(rpc accept_invite "$token" \
    "{\"p_token\":\"$invite_token\",\"p_staff_name\":\"$full_name\"}")"
  split_response "$response"
  [[ "$HTTP_STATUS" == "200" ]] || die "Invitation acceptance failed (HTTP $HTTP_STATUS)"
  ACCEPTED_STAFF_ID="$(json_field "$HTTP_BODY" p_staff_id)"
  ACCEPTED_BUSINESS_ID="$(json_field "$HTTP_BODY" p_business_id)"
  ACCEPTED_ROLE="$(json_field "$HTTP_BODY" p_role)"
  [[ -n "$ACCEPTED_STAFF_ID" && -n "$ACCEPTED_BUSINESS_ID" && -n "$ACCEPTED_ROLE" ]] || die "Invitation acceptance returned incomplete membership data"
}

cleanup() {
  local business_id metadata organization_id user_id
  [[ -n "$SERVICE_KEY" && -n "$BASE" ]] || return 0
  printf 'CLEANUP: removing only this run’s disposable businesses and users\n'
  for business_id in "\${BUSINESS_IDS[@]:-}"; do
    [[ -n "$business_id" ]] || continue
    metadata="$(request GET "$BASE/rest/v1/businesses?id=eq.$business_id&select=organization_id" "$SERVICE_KEY" "" "$SERVICE_KEY")"
    split_response "$metadata"
    organization_id="$(json_field "$HTTP_BODY" organization_id)"
    service_delete "businesses?id=eq.$business_id"
    if [[ -n "$organization_id" ]]; then
      # The business FK restricts organization deletion; delete the business first.
      service_delete "organizations?id=eq.$organization_id"
    fi
  done
  for user_id in "\${USER_IDS[@]:-}"; do
    [[ -n "$user_id" ]] || continue
    request DELETE "$BASE/auth/v1/admin/users/$user_id" "$SERVICE_KEY" "" "$SERVICE_KEY" >/dev/null || true
  done
}

trap cleanup EXIT

[[ "\${CUSTOMER_ONE_PRODUCTION_E2E:-0}" == "1" ]] || die "Refusing to write production data. Set CUSTOMER_ONE_PRODUCTION_E2E=1 only after explicit approval."
[[ -n "$BASE" && -n "$KEY" && -n "$SERVICE_KEY" ]] || die "SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are required."
[[ "$BASE" == *"$EXPECTED_PROJECT_REF.supabase.co" ]] || die "Supabase URL is not the expected production project."
[[ "$APP_URL" == "https://app.avenize.com" || "$APP_URL" == "https://app.avenize.com/" ]] || die "APP_URL must be the production app origin."

APP_STATUS="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' "$APP_URL" || true)"
[[ "$APP_STATUS" == "200" ]] && pass "Production app responds HTTP 200" || die "Production app returned HTTP $APP_STATUS"

# Fresh, disposable identities: owner, invited manager, invited base staff,
# and a second owner used only for tenant-isolation assertions.
OWNER_EMAIL="customer-one-owner-$STAMP@example.com"
MANAGER_EMAIL="customer-one-manager-$STAMP@example.com"
STAFF_EMAIL="customer-one-staff-$STAMP@example.com"
OTHER_OWNER_EMAIL="customer-one-other-owner-$STAMP@example.com"
OWNER_PASSWORD="E2e!$STAMP-owner#A"
MANAGER_PASSWORD="E2e!$STAMP-manager#B"
STAFF_PASSWORD="E2e!$STAMP-staff#C"
OTHER_OWNER_PASSWORD="E2e!$STAMP-other#D"

create_auth_user "$OWNER_EMAIL" "$OWNER_PASSWORD" "Customer One E2E Owner"
OWNER_USER_ID="$CREATED_USER_ID"
login_user "$OWNER_EMAIL" "$OWNER_PASSWORD"
OWNER_TOKEN="$ACCESS_TOKEN"
create_business "$OWNER_TOKEN" "Customer One E2E $STAMP"
BUSINESS_ID="$CREATED_BUSINESS_ID"
OWNER_STAFF_ID="$CREATED_STAFF_ID"
pass "Owner signs in and creates a fresh business"

create_invite "$OWNER_TOKEN" "$MANAGER_EMAIL" "manager" "Customer One E2E Manager" "$BUSINESS_ID"
MANAGER_INVITE_TOKEN="$INVITE_TOKEN"
create_auth_user "$MANAGER_EMAIL" "$MANAGER_PASSWORD" "Customer One E2E Manager"
login_user "$MANAGER_EMAIL" "$MANAGER_PASSWORD"
MANAGER_TOKEN="$ACCESS_TOKEN"
accept_invite "$MANAGER_TOKEN" "$MANAGER_INVITE_TOKEN" "Customer One E2E Manager"
MANAGER_STAFF_ID="$ACCEPTED_STAFF_ID"
[[ "$ACCEPTED_BUSINESS_ID" == "$BUSINESS_ID" && "$ACCEPTED_ROLE" == "manager" ]] || die "Manager accepted the invitation with the wrong business or role"
pass "Owner invites manager; manager signs in and accepts the invitation"

CONTACT_RESPONSE="$(rest_post contacts "$MANAGER_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"full_name\":\"Customer One Contact $STAMP\",\"email\":\"customer-one-contact-$STAMP@example.com\"}")"
split_response "$CONTACT_RESPONSE"
[[ "$HTTP_STATUS" == "201" ]] || die "Manager could not create contact (HTTP $HTTP_STATUS): $HTTP_BODY"
CONTACT_ID="$(json_field "$HTTP_BODY" id)"
[[ -n "$CONTACT_ID" ]] || die "Contact insert returned no ID"
pass "Manager creates a contact"

DEAL_RESPONSE="$(rest_post deals "$MANAGER_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"Customer One Deal $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":100000,\"probability\":50}")"
split_response "$DEAL_RESPONSE"
[[ "$HTTP_STATUS" == "201" ]] || die "Manager could not create linked deal (HTTP $HTTP_STATUS): $HTTP_BODY"
DEAL_ID="$(json_field "$HTTP_BODY" id)"
[[ -n "$DEAL_ID" ]] || die "Deal insert returned no ID"
pass "Manager creates a deal linked to the contact"

INVOICE_RESPONSE="$(rpc create_invoice_with_deal "$MANAGER_TOKEN" \
  "{\"p_client_name\":\"Customer One Contact $STAMP\",\"p_items\":[{\"description\":\"Customer One service\",\"quantity\":1,\"unit_price\":100000}],\"p_staff_id\":\"$MANAGER_STAFF_ID\",\"p_business_id\":\"$BUSINESS_ID\",\"p_deal_id\":\"$DEAL_ID\"}")"
split_response "$INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" ]] || die "Manager invoice RPC failed (HTTP $HTTP_STATUS): $HTTP_BODY"
[[ "$(json_field "$HTTP_BODY" ok)" == "true" ]] || die "Manager invoice creation rejected: $HTTP_BODY"
INVOICE_ID="$(json_field "$HTTP_BODY" invoice_id)"
[[ -n "$INVOICE_ID" ]] || die "Invoice RPC returned no invoice ID"
INVOICE_READ="$(rest_get "invoices?id=eq.$INVOICE_ID&select=id,business_id,deal_id" "$MANAGER_TOKEN")"
split_response "$INVOICE_READ"
[[ "$HTTP_STATUS" == "200" ]] || die "Manager could not read the created invoice"
[[ "$(json_field "$HTTP_BODY" deal_id)" == "$DEAL_ID" ]] || die "Invoice did not persist its deal relationship"
pass "Manager raises an invoice linked to the deal"

# Base staff is intentionally view-only for contact/deal/invoice creation.
create_invite "$MANAGER_TOKEN" "$STAFF_EMAIL" "staff" "Customer One E2E Staff" "$BUSINESS_ID"
STAFF_INVITE_TOKEN="$INVITE_TOKEN"
create_auth_user "$STAFF_EMAIL" "$STAFF_PASSWORD" "Customer One E2E Staff"
login_user "$STAFF_EMAIL" "$STAFF_PASSWORD"
STAFF_TOKEN="$ACCESS_TOKEN"
accept_invite "$STAFF_TOKEN" "$STAFF_INVITE_TOKEN" "Customer One E2E Staff"
STAFF_STAFF_ID="$ACCEPTED_STAFF_ID"
[[ "$ACCEPTED_BUSINESS_ID" == "$BUSINESS_ID" && "$ACCEPTED_ROLE" == "staff" ]] || die "Base staff accepted the invitation with the wrong business or role"

STAFF_CONTACT_RESPONSE="$(rest_post contacts "$STAFF_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"full_name\":\"Must Be Denied $STAMP\",\"email\":\"must-be-denied-$STAMP@example.com\"}")"
split_response "$STAFF_CONTACT_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Base staff unexpectedly created a contact (HTTP $HTTP_STATUS)"
STAFF_DEAL_RESPONSE="$(rest_post deals "$STAFF_TOKEN" \
  "{\"business_id\":\"$BUSINESS_ID\",\"title\":\"Must Be Denied $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":1,\"probability\":1}")"
split_response "$STAFF_DEAL_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Base staff unexpectedly created a deal (HTTP $HTTP_STATUS)"
STAFF_INVOICE_RESPONSE="$(rpc create_invoice "$STAFF_TOKEN" \
  "{\"p_client_name\":\"Must Be Denied\",\"p_items\":[{\"description\":\"Denied\",\"quantity\":1,\"unit_price\":1}],\"p_staff_id\":\"$STAFF_STAFF_ID\",\"p_business_id\":\"$BUSINESS_ID\"}")"
split_response "$STAFF_INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" && "$(json_field "$HTTP_BODY" error)" == "NOT_AUTHORIZED" ]] || die "Base staff invoice denial control did not return NOT_AUTHORIZED: $HTTP_BODY"
pass "Base staff can sign in but cannot create contacts, deals or invoices"

# A second business must not be able to read the first business’s records or
# attach its contact/deal to a new record.
create_auth_user "$OTHER_OWNER_EMAIL" "$OTHER_OWNER_PASSWORD" "Customer One E2E Other Owner"
login_user "$OTHER_OWNER_EMAIL" "$OTHER_OWNER_PASSWORD"
OTHER_OWNER_TOKEN="$ACCESS_TOKEN"
create_business "$OTHER_OWNER_TOKEN" "Customer One Isolation E2E $STAMP"
OTHER_BUSINESS_ID="$CREATED_BUSINESS_ID"
pass "Second owner creates an isolated business"

for resource_id in "$CONTACT_ID" "$DEAL_ID" "$INVOICE_ID"; do
  case "$resource_id" in
    "$CONTACT_ID") table="contacts" ;;
    "$DEAL_ID") table="deals" ;;
    "$INVOICE_ID") table="invoices" ;;
  esac
  READ_RESPONSE="$(rest_get "$table?id=eq.$resource_id&select=id" "$OTHER_OWNER_TOKEN")"
  split_response "$READ_RESPONSE"
  [[ "$HTTP_STATUS" == "200" && "$(json_empty_array "$HTTP_BODY")" == "true" ]] || die "Second business could read first business $table data"
done

CROSS_DEAL_RESPONSE="$(rest_post deals "$OTHER_OWNER_TOKEN" \
  "{\"business_id\":\"$OTHER_BUSINESS_ID\",\"title\":\"Cross Tenant Must Fail $STAMP\",\"contact_id\":\"$CONTACT_ID\",\"contact_name\":\"Customer One Contact $STAMP\",\"stage\":\"active\",\"value\":1,\"probability\":1}")"
split_response "$CROSS_DEAL_RESPONSE"
[[ "$HTTP_STATUS" -ge 400 ]] || die "Second business linked a deal to another business’s contact"
CROSS_INVOICE_RESPONSE="$(rpc create_invoice_with_deal "$OTHER_OWNER_TOKEN" \
  "{\"p_client_name\":\"Cross Tenant\",\"p_items\":[{\"description\":\"Must fail\",\"quantity\":1,\"unit_price\":1}],\"p_staff_id\":\"$CREATED_STAFF_ID\",\"p_business_id\":\"$OTHER_BUSINESS_ID\",\"p_deal_id\":\"$DEAL_ID\"}")"
split_response "$CROSS_INVOICE_RESPONSE"
[[ "$HTTP_STATUS" == "200" && "$(json_field "$HTTP_BODY" error)" == "DEAL_NOT_IN_BUSINESS" ]] || die "Cross-business invoice deal link was not rejected: $HTTP_BODY"
pass "Tenant isolation holds for contact, deal and invoice records"

printf '\nCustomer One production-path result: %s passed, %s failed\n' "$PASS" "$FAIL"
[[ "$FAIL" -eq 0 ]] || exit 1
