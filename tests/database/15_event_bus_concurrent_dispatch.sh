#!/usr/bin/env bash
# True-overlap concurrency check for the event-bus duplicate-processing guard.
#
# tests/database/14_event_bus_duplicate_processing.sql asserts the guard's
# observable contract from a single session. This script drives the case that
# contract exists for: two independent backends dispatching the SAME event at
# the same time, with a sleeping handler forcing overlap.
#
# Without the advisory-lock re-check in process_business_event, both workers run
# every handler and the probe records 2 invocations. With it, the second worker
# blocks on the lock, then observes processed = true and returns: 1 invocation.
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
select 'ConcurrentDispatchProbe', 'concurrent_dispatch_handler', 1, true
where not exists (
  select 1 from public.business_event_handlers where event_type='ConcurrentDispatchProbe'
);

truncate public.concurrent_dispatch_probe;
delete from public.business_events where event_type='ConcurrentDispatchProbe';
insert into public.business_events (id, business_id, event_type, entity_type, payload, source)
values ('c0c00000-0000-0000-0000-0000000000c0', 'b0c00000-0000-0000-0000-0000000000b0',
        'ConcurrentDispatchProbe', 'test', '{}'::jsonb, 'system');
SQL

EVENT='c0c00000-0000-0000-0000-0000000000c0'

# ---- two overlapping backends ---------------------------------------------
q "select public.process_business_event('$EVENT');" >/dev/null 2>&1 &
first_pid=$!
sleep 0.3   # second worker arrives while the first is inside the 2s handler
q "select public.process_business_event('$EVENT');" >/dev/null 2>&1
wait "$first_pid" 2>/dev/null

INVOCATIONS=$(q "select count(*) from public.concurrent_dispatch_probe;")

# ---- cleanup --------------------------------------------------------------
q "delete from public.business_event_handlers where event_type='ConcurrentDispatchProbe';" >/dev/null
q "delete from public.business_events where event_type='ConcurrentDispatchProbe';" >/dev/null
q "drop function if exists public.concurrent_dispatch_handler(uuid);" >/dev/null
q "drop table if exists public.concurrent_dispatch_probe;" >/dev/null

if [ "$INVOCATIONS" = "1" ]; then
  echo "PASS: concurrent dispatch invoked the handler once (invocations=$INVOCATIONS)"
  exit 0
fi

echo "FAIL: concurrent dispatch invoked the handler $INVOCATIONS times (expected 1)" >&2
echo "      process_business_event is not serializing per event." >&2
exit 1
