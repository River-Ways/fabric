#!/usr/bin/env bash
# ============================================================================
# Support Command Centre - P1 proposal concurrency regression
# ============================================================================
# Two simultaneous support_apply_suggestion() calls on the same proposal must
# produce exactly one reply and one "already_applied" result. The RPC takes a
# FOR UPDATE lock on the proposal row; this proves the second caller waits and
# then observes the committed state instead of writing a duplicate.
#
#   bash tests/database/67_support_p1_concurrency.sh "postgresql://..."
# ============================================================================
set -euo pipefail

DB_URL="${1:-${DB_URL:-}}"
if [ -z "$DB_URL" ]; then
  echo "usage: $0 <postgres-url>" >&2
  exit 2
fi

WORK="$(mktemp -d)"
FIXTURE_SQL="$(cat <<'SQL'
WITH org AS (
  INSERT INTO organizations (id, name)
  VALUES (gen_random_uuid(), 'P1 concurrency org ' || gen_random_uuid())
  RETURNING id
), biz AS (
  INSERT INTO businesses (id, name, organization_id, base_currency)
  SELECT gen_random_uuid(), 'P1 concurrency business ' || gen_random_uuid(), org.id, 'NGN'
  FROM org
  RETURNING id, organization_id
), usr AS (
  INSERT INTO auth.users (id, email)
  VALUES (gen_random_uuid(), 'p1-concurrency-' || gen_random_uuid() || '@example.com')
  RETURNING id
), stf AS (
  INSERT INTO staff (id, business_id, user_id, name, full_name, email, role, active)
  SELECT gen_random_uuid(), biz.id, usr.id, 'P1 Concurrency', 'P1 Concurrency',
         'p1-concurrency-' || gen_random_uuid() || '@example.com', 'owner', true
  FROM biz, usr
  RETURNING id, business_id
), tk AS (
  INSERT INTO tickets (id, business_id, subject, status, priority, created_by)
  SELECT gen_random_uuid(), biz.id, 'P1 concurrency case', 'open', 'medium', stf.id
  FROM biz, stf
  RETURNING id, business_id
), sg AS (
  INSERT INTO support_ai_suggestions
    (business_id, case_id, kind, title, body, evidence, action, confidence,
     status, suggestion_key, proposed_by)
  SELECT tk.business_id, tk.id, 'reply', 'P1 concurrency proposal',
         'P1 concurrency note', '{}'::jsonb,
         '{"type":"internal_note","text":"P1 concurrency note"}'::jsonb,
         0.9, 'proposed', 'p1-conc-' || gen_random_uuid(), stf.id
  FROM tk, stf
  RETURNING id, case_id
)
SELECT biz.organization_id, biz.id, tk.id, sg.id, usr.id
FROM biz, tk, sg, usr;
SQL
)"

IDS="$(psql "$DB_URL" -v ON_ERROR_STOP=1 -At -F '|' -c "$FIXTURE_SQL")"
IFS='|' read -r ORG BIZ CASE_ID SG USER_ID <<< "$IDS"
if [ -z "${SG:-}" ]; then
  echo "FAIL: fixture did not return ids: $IDS" >&2
  exit 1
fi

cleanup() {
  psql "$DB_URL" -q -c "
    DELETE FROM support_ai_suggestions WHERE business_id = '$BIZ';
    DELETE FROM ticket_replies WHERE ticket_id IN (SELECT id FROM tickets WHERE business_id = '$BIZ');
    DELETE FROM tickets WHERE business_id = '$BIZ';
    DELETE FROM staff WHERE business_id = '$BIZ';
    DELETE FROM businesses WHERE id = '$BIZ';
    DELETE FROM organizations WHERE id = '$ORG';
    DELETE FROM auth.users WHERE id = '$USER_ID';
  " >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

apply() {
  psql "$DB_URL" -v ON_ERROR_STOP=1 -At -c "
    SELECT set_config('request.jwt.claims',
      json_build_object('sub', '$USER_ID', 'role', 'authenticated')::text, false);
    SELECT support_apply_suggestion('$SG');
  " 2>&1
}

apply > "$WORK/a" &
A=$!
apply > "$WORK/b" &
B=$!
wait "$A" || true
wait "$B" || true

FAIL=0
APPLIED=0
ALREADY=0
for f in "$WORK/a" "$WORK/b"; do
  if grep -q '"ok": true' "$f"; then APPLIED=$((APPLIED + 1)); fi
  if grep -q '"already_applied": true' "$f"; then ALREADY=$((ALREADY + 1)); fi
done
if [ "$APPLIED" -ne 2 ]; then
  echo "FAIL: expected 2 successful results, got $APPLIED" >&2
  cat "$WORK/a" "$WORK/b" >&2
  FAIL=1
fi
if [ "$ALREADY" -ne 1 ]; then
  echo "FAIL: expected exactly one already_applied result, got $ALREADY" >&2
  cat "$WORK/a" "$WORK/b" >&2
  FAIL=1
fi

REPLIES="$(psql "$DB_URL" -At -c "
  SELECT count(*) FROM ticket_replies
  WHERE ticket_id = '$CASE_ID' AND content = 'P1 concurrency note';
")"
if [ "$REPLIES" -ne 1 ]; then
  echo "FAIL: expected exactly one reply, got $REPLIES" >&2
  FAIL=1
fi

STATUS="$(psql "$DB_URL" -At -c "SELECT status FROM support_ai_suggestions WHERE id = '$SG';")"
if [ "$STATUS" != "applied" ]; then
  echo "FAIL: expected suggestion status applied, got $STATUS" >&2
  FAIL=1
fi

if [ "$FAIL" -ne 0 ]; then
  exit 1
fi

echo "SUPPORT P1 CONCURRENCY: PASS (one reply, one already_applied)"
