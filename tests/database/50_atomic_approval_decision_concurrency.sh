#!/usr/bin/env bash
# Two authenticated sessions race to decide one pending approval.
# Exactly one transaction may commit an action/status transition.
set -euo pipefail

: "${PGHOST:?PGHOST is required}"
: "${PGUSER:?PGUSER is required}"
: "${PGPASSWORD:?PGPASSWORD is required}"
: "${PGDATABASE:?PGDATABASE is required}"

actor='a6000000-0000-0000-0000-000000000001'
requester='a6000000-0000-0000-0000-000000000002'
org='a6000000-0000-0000-0000-000000000003'
business='a6000000-0000-0000-0000-000000000004'
approval='a6000000-0000-0000-0000-000000000005'
entity='a6000000-0000-0000-0000-000000000006'

tmp="$(mktemp -d)"
a_log="$tmp/session-a.log"
b_log="$tmp/session-b.log"
ready_file="$tmp/session-a-ready"
a_pid=''
b_pid=''
fixture_created=0

cleanup() {
  if [[ -n "$b_pid" ]]; then
    kill "$b_pid" 2>/dev/null || true
    wait "$b_pid" 2>/dev/null || true
  fi
  if [[ -n "$a_pid" ]]; then
    kill "$a_pid" 2>/dev/null || true
    wait "$a_pid" 2>/dev/null || true
  fi
  if [[ "$fixture_created" -eq 1 ]]; then
    psql -X -v ON_ERROR_STOP=1 -q <<SQL >/dev/null 2>&1 || true
DELETE FROM public.action_protocol_runs
WHERE business_id = '$business' AND context->>'approval_id' = '$approval';
DELETE FROM public.entity_freshness
WHERE business_id = '$business' AND entity_type = 'approval' AND entity_id = '$approval';
DELETE FROM public.business_events
WHERE business_id = '$business' AND entity_type = 'approval' AND entity_id = '$approval';
DELETE FROM public.approval_actions WHERE approval_id = '$approval';
DELETE FROM public.approvals WHERE id = '$approval';
DELETE FROM public.authority_graph WHERE business_id = '$business';
DELETE FROM public.staff WHERE business_id = '$business';
DELETE FROM public.businesses WHERE id = '$business';
DELETE FROM public.organizations WHERE id = '$org';
DELETE FROM auth.users WHERE id IN ('$actor', '$requester');
SQL
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

# These fixed fixture IDs are intentionally stable for readable logs, but
# must never overwrite or clean up a pre-existing record. Fail closed before
# any INSERT if a prior/parallel run or real row already owns one.
psql -X -v ON_ERROR_STOP=1 -q <<SQL
BEGIN;
SELECT pg_advisory_xact_lock(hashtextextended('avenize-approval-decision-concurrency-fixture', 0));
DO \$guard\$
BEGIN
  IF EXISTS (SELECT 1 FROM auth.users WHERE id IN (
       'a6000000-0000-0000-0000-000000000001',
       'a6000000-0000-0000-0000-000000000002'))
     OR EXISTS (SELECT 1 FROM public.organizations
                WHERE id = 'a6000000-0000-0000-0000-000000000003')
     OR EXISTS (SELECT 1 FROM public.businesses
                WHERE id = 'a6000000-0000-0000-0000-000000000004')
     OR EXISTS (SELECT 1 FROM public.staff WHERE id IN (
       'a6000000-0000-0000-0000-000000000001',
       'a6000000-0000-0000-0000-000000000002'))
     OR EXISTS (SELECT 1 FROM public.approvals
                WHERE id = 'a6000000-0000-0000-0000-000000000005')
     OR EXISTS (SELECT 1 FROM public.approval_actions
                WHERE approval_id = 'a6000000-0000-0000-0000-000000000005')
     OR EXISTS (SELECT 1 FROM public.business_events
                WHERE entity_id = 'a6000000-0000-0000-0000-000000000005')
     OR EXISTS (SELECT 1 FROM public.action_protocol_runs
                WHERE context->>'approval_id' = 'a6000000-0000-0000-0000-000000000005') THEN
    RAISE EXCEPTION 'reserved approval concurrency fixture IDs already exist; refusing to mutate or clean up existing data';
  END IF;
END
\$guard\$;
INSERT INTO auth.users (id, email) VALUES
  ('$actor', 'approval-race-actor@runtime.test'),
  ('$requester', 'approval-race-requester@runtime.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id, name)
VALUES ('$org', 'Approval Race Test Org') ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES ('$business', 'Approval Race Test Business', '$org') ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff
  (id, business_id, user_id, name, email, role, member_kind, is_active, active)
VALUES
  ('$actor', '$business', '$actor', 'Race Approver', 'approval-race-actor@runtime.test', 'staff', 'staff', TRUE, TRUE),
  ('$requester', '$business', '$requester', 'Race Requester', 'approval-race-requester@runtime.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.authority_graph
  (business_id, staff_id, entity_type, authority_type, approval_limit, is_active)
VALUES ('$business', '$actor', 'expense', 'approve', 10000, TRUE)
ON CONFLICT DO NOTHING;
INSERT INTO public.approvals
  (id, business_id, entity_type, entity_id, requester_id, current_step, total_steps, status, amount, description)
VALUES ('$approval', '$business', 'expense', '$entity', '$requester', 1, 1, 'pending', 125, 'Concurrent decision test');
COMMIT;
SQL
fixture_created=1

# Session A commits its decision but deliberately holds the transaction open
# long enough for session B to block on the same approval row.
PGAPPNAME=avenize-approval-race-session-a psql -X -v ON_ERROR_STOP=1 -qAt >"$a_log" 2>&1 <<SQL &
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"$actor","role":"authenticated"}', TRUE);
SELECT public.decide_approval('$approval', 'approve', 'session A');
\! touch "$ready_file"
DO \$wait\$
DECLARE
  v_blocked BOOLEAN := FALSE;
  i INTEGER;
BEGIN
  -- Hold the approval row until session B is demonstrably blocked on the
  -- transaction that owns the row lock; avoid a fixed-sleep race.
  FOR i IN 1..300 LOOP
    SELECT EXISTS (
      SELECT 1 FROM pg_stat_activity
      WHERE application_name = 'avenize-approval-race-session-b'
        AND state = 'active'
        AND wait_event_type = 'Lock'
        AND wait_event = 'transactionid'
    ) INTO v_blocked;
    EXIT WHEN v_blocked;
    PERFORM pg_sleep(0.1);
  END LOOP;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'session B never blocked on the approval row transaction';
  END IF;
END
\$wait\$;
COMMIT;
SQL
a_pid=$!

# Wait until A has returned from decide_approval (and therefore holds the row
# lock) before launching B. Fail closed if A exits or does not reach the marker.
ready=0
for _ in $(seq 1 100); do
  if [[ -f "$ready_file" ]]; then
    ready=1
    break
  fi
  if ! kill -0 "$a_pid" 2>/dev/null; then
    cat "$a_log"
    echo "FAIL: session A exited before acquiring the approval decision lock" >&2
    exit 1
  fi
  sleep 0.1
done
if [[ "$ready" -ne 1 ]]; then
  cat "$a_log"
  echo "FAIL: session A did not reach the row-lock-held marker" >&2
  exit 1
fi

# Session B must wait for A, then observe a non-pending row and fail without
# appending a second action.
PGAPPNAME=avenize-approval-race-session-b psql -X -v ON_ERROR_STOP=1 -qAt >"$b_log" 2>&1 <<SQL &
BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"$actor","role":"authenticated"}', TRUE);
SELECT public.decide_approval('$approval', 'approve', 'session B');
COMMIT;
SQL
b_pid=$!

# Prove B is actually blocked on A's row lock. A later serial failure after
# A commits is not evidence of concurrency and must not pass this test.
blocked=0
for _ in $(seq 1 300); do
  waiting="$(psql -X -qAt -c "SELECT EXISTS (
    SELECT 1 FROM pg_stat_activity
    WHERE application_name = 'avenize-approval-race-session-b'
      AND state = 'active'
      AND wait_event_type = 'Lock'
      AND wait_event = 'transactionid'
  );")"
  if [[ "$waiting" == "t" ]]; then
    blocked=1
    break
  fi
  if ! kill -0 "$b_pid" 2>/dev/null; then
    break
  fi
  sleep 0.1
done
if [[ "$blocked" -ne 1 ]]; then
  cat "$a_log" "$b_log"
  echo "FAIL: session B never waited on session A's approval row lock" >&2
  exit 1
fi

b_status=0
if wait "$b_pid"; then
  b_status=0
else
  b_status=$?
fi
b_pid=''
if [[ "$b_status" -eq 0 ]]; then
  echo "FAIL: both concurrent approval decisions succeeded" >&2
  cat "$b_log"
  exit 1
fi
if ! grep -q 'Approval is no longer pending' "$b_log"; then
  echo "FAIL: session B failed for an unexpected reason" >&2
  cat "$b_log"
  exit 1
fi

wait "$a_pid"
a_pid=''

# Verify the committed outcome is exactly one status transition and one audit.
psql -X -v ON_ERROR_STOP=1 -qAt -c "
SELECT status = 'approved'
   AND (SELECT count(*) FROM public.approval_actions WHERE approval_id = '$approval') = 1
FROM public.approvals WHERE id = '$approval';
" | grep -qx 't'

echo "PASS: concurrent decisions serialize; one action and one status transition committed"
