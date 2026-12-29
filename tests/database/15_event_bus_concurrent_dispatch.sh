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
