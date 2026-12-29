#!/usr/bin/env bash
# True-overlap concurrency checks for the event-bus guards.
#
# 1. Two backends dispatching the SAME event row must invoke its handler once.
# 2. Two backends emitting the SAME logical event must receive the same event
#    id, insert one row, and invoke downstream handlers once.
#
# Usage: tests/database/15_event_bus_concurrent_dispatch.sh [database]
# Requires: a running postgres reachable through $PSQL (default: local psql).
# Set PSQL to wrap a container, e.g.
#   PSQL="sudo docker exec -i pgci psql -U postgres" tests/database/15_...sh mydb

set -uo pipefail

DB="${1:-postgres}"
PSQL="${PSQL:-psql -U postgres}"
read -r -a PSQL_ARR <<<"$PSQL"

q() { "${PSQL_ARR[@]}" -d "$DB" -tAc "$1"; }
f() { "${PSQL_ARR[@]}" -d "$DB" -v ON_ERROR_STOP=1 -f -; }

# ---- fixtures --------------------------------------------------------------
f <<'SQL' >/dev/null
insert into public.organizations (id, name)
select 'a0c00000-0000-0000-0000-0000000000a0', 'Concurrent Dispatch Org'
where not exists (select 1 from public.organizations where id='a0c00000-0000-0000-0000-0000000000a0');

insert into public.businesses (id, name, organization_id)
select 'b0c00000-0000-0000-0000-0000000000b0', 'Concurrent Dispatch Biz',
       'a0c00000-0000-0000-0000-0000000000a0'
where not exists (select 1 from public.businesses where id='b0c00000-0000-0000-0000-0000000000b0');

create table if not exists public.concurrent_dispatch_probe (
  id bigserial primary key,
  event_id uuid not null,
  invoked_at timestamptz not null default now()
);

create or replace function public.concurrent_dispatch_handler(p_event_id uuid)
returns void language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  -- Force a deterministic overlap window instead of relying on timing luck.
  perform pg_sleep(2);
  insert into public.concurrent_dispatch_probe (event_id) values (p_event_id);
end;
$$;

insert into public.business_event_handlers (event_type, handler_fn, run_order, is_active)
values
  ('ConcurrentDispatchProbe', 'concurrent_dispatch_handler', 1, true),
  ('ConcurrentEmitProbe', 'concurrent_dispatch_handler', 1, true)
on conflict (event_type, handler_fn) do update set is_active = true;

truncate public.concurrent_dispatch_probe;
delete from public.business_events
where event_type in ('ConcurrentDispatchProbe', 'ConcurrentEmitProbe');
insert into public.business_events (id, business_id, event_type, entity_type, payload, source)
values ('c0c00000-0000-0000-0000-0000000000c0', 'b0c00000-0000-0000-0000-0000000000b0',
        'ConcurrentDispatchProbe', 'test', '{}'::jsonb, 'system');
SQL

# ---- case 1: two workers dispatch the same event row -----------------------
EVENT='c0c00000-0000-0000-0000-0000000000c0'
q "select public.process_business_event('$EVENT');" >/dev/null 2>&1 &
first_pid=$!
sleep 0.3
q "select public.process_business_event('$EVENT');" >/dev/null 2>&1
wait "$first_pid" 2>/dev/null
DISPATCH_INVOCATIONS=$(q "select count(*) from public.concurrent_dispatch_probe;")

# ---- case 2: two emitters race on the same logical idempotency key ---------
q "truncate public.concurrent_dispatch_probe;" >/dev/null
tmp1=$(mktemp)
tmp2=$(mktemp)
EMIT_SQL="select public.emit_business_event(
  'b0c00000-0000-0000-0000-0000000000b0',
  'ConcurrentEmitProbe',
  'test',
  'd0c00000-0000-0000-0000-0000000000d0',
  '{\"race\":\"same\"}'::jsonb
);"
q "$EMIT_SQL" >"$tmp1" 2>/dev/null &
emit1_pid=$!
sleep 0.3
q "$EMIT_SQL" >"$tmp2" 2>/dev/null &
emit2_pid=$!
wait "$emit1_pid" 2>/dev/null
wait "$emit2_pid" 2>/dev/null
EMIT_ID1=$(tr -d '[:space:]' <"$tmp1")
EMIT_ID2=$(tr -d '[:space:]' <"$tmp2")
EMIT_ROWS=$(q "select count(*) from public.business_events
  where business_id='b0c00000-0000-0000-0000-0000000000b0'
    and event_type='ConcurrentEmitProbe'
    and entity_type='test'
    and entity_id='d0c00000-0000-0000-0000-0000000000d0'
    and payload='{\"race\":\"same\"}'::jsonb;")
EMIT_INVOCATIONS=$(q "select count(*) from public.concurrent_dispatch_probe;")


# ---- case 3: retry worker and direct dispatcher use the same lock order -----
# The direct dispatcher owns the per-event advisory lock, then updates the
# event row. The retry worker must wait for that advisory lock BEFORE taking
# its row lock. If it locks the row first, this overlap deadlocks when the
# dispatcher tries to persist its outcome.
# UUID zero is the minimum possible UUID. Combined with -infinity below and
# ORDER BY next_retry_at, id in the worker, this fixture is guaranteed to be
# the first due candidate even when unrelated approval retries exist.
RETRY_EVENT='00000000-0000-0000-0000-000000000000'
RETRY_READY=$(mktemp)
RETRY_A_LOG=$(mktemp)
RETRY_B_LOG=$(mktemp)
retry_a_pid=''
retry_b_pid=''

retry_cleanup() {
  if [[ -n "$retry_b_pid" ]]; then
    kill "$retry_b_pid" 2>/dev/null || true
    wait "$retry_b_pid" 2>/dev/null || true
  fi
  if [[ -n "$retry_a_pid" ]]; then
    kill "$retry_a_pid" 2>/dev/null || true
    wait "$retry_a_pid" 2>/dev/null || true
  fi
  q "delete from public.business_events where id='$RETRY_EVENT';" >/dev/null 2>&1 || true
  rm -f "$RETRY_READY" "$RETRY_A_LOG" "$RETRY_B_LOG"
}
trap retry_cleanup EXIT

f <<SQL >/dev/null
DO \$fixture\$
BEGIN
  IF EXISTS (SELECT 1 FROM public.business_events WHERE id = '$RETRY_EVENT') THEN
    RAISE EXCEPTION 'reserved retry-order fixture UUID already exists: %', '$RETRY_EVENT';
  END IF;
END
\$fixture\$;

insert into public.business_events
  (id, business_id, event_type, entity_type, payload, source,
   processed, processing_error, retry_count, next_retry_at, dead_lettered)
values
  ('$RETRY_EVENT', 'b0c00000-0000-0000-0000-0000000000b0',
   'approval_step_approved', 'approval', '{}'::jsonb, 'system',
   true, 'test retry waiting for dispatcher lock', 0, '-infinity'::timestamptz, false);
SQL

# Session A models the canonical dispatcher: it takes the event advisory
# lock, then holds it briefly before writing the event outcome.
PGAPPNAME=avenize-retry-order-dispatcher "${PSQL_ARR[@]}" -d "$DB" -v ON_ERROR_STOP=1 -qAt >"$RETRY_A_LOG" 2>&1 <<SQL &
BEGIN;
SELECT pg_advisory_xact_lock(hashtext('business_event'), hashtext('$RETRY_EVENT'::text));
\! touch "$RETRY_READY"
DO \$wait\$
DECLARE
  v_waiting BOOLEAN := FALSE;
  i INTEGER;
BEGIN
  -- Do not rely on a fixed sleep: hold the advisory lock until session B is
  -- demonstrably blocked on that exact lock.
  FOR i IN 1..300 LOOP
    SELECT EXISTS (
      SELECT 1 FROM pg_stat_activity
      WHERE application_name = 'avenize-retry-order-worker'
        AND state = 'active'
        AND wait_event_type = 'Lock'
        AND wait_event = 'advisory'
    ) INTO v_waiting;
    EXIT WHEN v_waiting;
    PERFORM pg_sleep(0.1);
  END LOOP;
  IF NOT v_waiting THEN
    RAISE EXCEPTION 'retry worker never waited on the dispatch advisory lock';
  END IF;
END
\$wait\$;
UPDATE public.business_events
SET processed = true, processing_error = NULL, next_retry_at = NULL
WHERE id = '$RETRY_EVENT';
COMMIT;
SQL
retry_a_pid=$!

ready=0
for _ in $(seq 1 100); do
  if [[ -f "$RETRY_READY" ]]; then ready=1; break; fi
  if ! kill -0 "$retry_a_pid" 2>/dev/null; then
    cat "$RETRY_A_LOG"
    echo "FAIL: direct dispatcher exited before acquiring its advisory lock" >&2
    exit 1
  fi
  sleep 0.1
done
if [[ "$ready" -ne 1 ]]; then
  cat "$RETRY_A_LOG"
  echo "FAIL: direct dispatcher did not reach the advisory-lock marker" >&2
  exit 1
fi

# Put this fixture at the oldest possible due timestamp so the worker's
# bounded global candidate scan reaches this exact event first, even if other
# migration/test fixtures left unrelated approval retries due in the database.
# Session B invokes the actual service-role retry worker. It must block on
# the advisory lock without holding the event row, then re-check the row after
# session A commits and skip the now-recovered event (return 0).
PGAPPNAME=avenize-retry-order-worker "${PSQL_ARR[@]}" -d "$DB" -v ON_ERROR_STOP=1 -qAt >"$RETRY_B_LOG" 2>&1 <<SQL &
SET ROLE service_role;
SELECT public.retry_failed_approval_events(1);
RESET ROLE;
SQL
retry_b_pid=$!

waiting=0
for _ in $(seq 1 300); do
  state="$(q "select exists (
    select 1 from pg_stat_activity
    where application_name='avenize-retry-order-worker'
      and state='active' and wait_event_type='Lock' and wait_event='advisory'
  );")"
  if [[ "$state" == "t" ]]; then waiting=1; break; fi
  if ! kill -0 "$retry_b_pid" 2>/dev/null; then break; fi
  sleep 0.1
done
if [[ "$waiting" -ne 1 ]]; then
  cat "$RETRY_A_LOG" "$RETRY_B_LOG"
  echo "FAIL: retry worker did not wait on the dispatcher's per-event advisory lock" >&2
  exit 1
fi

if wait "$retry_a_pid"; then
  retry_a_pid=''
else
  status=$?
  retry_a_pid=''
  cat "$RETRY_A_LOG" "$RETRY_B_LOG"
  echo "FAIL: dispatcher could not persist its outcome while retry worker waited (status=$status)" >&2
  exit 1
fi
if wait "$retry_b_pid"; then
  retry_b_pid=''
else
  status=$?
  retry_b_pid=''
  cat "$RETRY_A_LOG" "$RETRY_B_LOG"
  echo "FAIL: retry worker failed after dispatcher released its advisory lock (status=$status)" >&2
  exit 1
fi

if ! grep -qx '0' "$RETRY_B_LOG"; then
  cat "$RETRY_B_LOG"
  echo "FAIL: retry worker did not revalidate and skip the recovered event" >&2
  exit 1
fi
q "select processed is true and processing_error is null and next_retry_at is null from public.business_events where id='$RETRY_EVENT';" | grep -qx 't'
echo "PASS: retry worker waits for dispatcher advisory lock before row lock and skips recovered event"

trap - EXIT
retry_cleanup

# ---- cleanup --------------------------------------------------------------
q "delete from public.business_event_handlers where event_type in ('ConcurrentDispatchProbe','ConcurrentEmitProbe');" >/dev/null
q "delete from public.business_events where event_type in ('ConcurrentDispatchProbe','ConcurrentEmitProbe');" >/dev/null
q "drop function if exists public.concurrent_dispatch_handler(uuid);" >/dev/null
q "drop table if exists public.concurrent_dispatch_probe;" >/dev/null
rm -f "$tmp1" "$tmp2"

FAILED=0
if [ "$DISPATCH_INVOCATIONS" = "1" ]; then
  echo "PASS: concurrent dispatch invoked the same-row handler once"
else
  echo "FAIL: same-row dispatch invoked handler $DISPATCH_INVOCATIONS times (expected 1)" >&2
  FAILED=1
fi

if [ -n "$EMIT_ID1" ] && [ "$EMIT_ID1" = "$EMIT_ID2" ] \
   && [ "$EMIT_ROWS" = "1" ] && [ "$EMIT_INVOCATIONS" = "1" ]; then
  echo "PASS: concurrent emitters returned one event id, inserted one row and invoked one handler"
else
  echo "FAIL: concurrent emit idempotency failed (ids=$EMIT_ID1/$EMIT_ID2 rows=$EMIT_ROWS handler_calls=$EMIT_INVOCATIONS)" >&2
  FAILED=1
fi

exit "$FAILED"
