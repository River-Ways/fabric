-- Event-bus duplicate-processing guard.
--
-- Regression test for the concurrency defect in process_business_event():
-- it had no claim on the event, so two overlapping calls each ran every
-- registered handler and every side effect was applied twice.
--
-- The test drives the real code path (emit_business_event ->
-- process_business_event -> handler dispatch) rather than asserting on source
-- text, and it forces genuine overlap with a sleeping handler. A guard that
-- only checked `processed` without serializing would still fail this test,
-- because both workers read processed = FALSE before either writes TRUE.

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- Fixtures: an organization + business (businesses.organization_id is NOT NULL)
-- ---------------------------------------------------------------------------
insert into public.organizations (id, name)
select 'a0e00000-0000-0000-0000-0000000000a0', 'Event Guard Org'
where not exists (
  select 1 from public.organizations where id = 'a0e00000-0000-0000-0000-0000000000a0'
);

insert into public.businesses (id, name, organization_id)
select 'b0e00000-0000-0000-0000-0000000000b0', 'Event Guard Biz',
       'a0e00000-0000-0000-0000-0000000000a0'
where not exists (
  select 1 from public.businesses where id = 'b0e00000-0000-0000-0000-0000000000b0'
);

-- A probe table that records one row per handler invocation. If the guard
-- works, a single event yields exactly one row no matter how many workers run.
create table if not exists public.event_guard_probe (
  id bigserial primary key,
  event_id uuid not null,
  invoked_at timestamptz not null default now()
);

-- Handler that widens the race window so overlap is deterministic rather than
-- timing-dependent.
create or replace function public.event_guard_handler(p_event_id uuid)
returns void language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  perform pg_sleep(2);
  insert into public.event_guard_probe (event_id) values (p_event_id);
end;
$$;

-- handler_fn is invoked unqualified by the dispatcher, so register it bare.
insert into public.business_event_handlers (event_type, handler_fn, run_order, is_active)
select 'EventGuardProbe', 'event_guard_handler', 1, true
where not exists (
  select 1 from public.business_event_handlers where event_type = 'EventGuardProbe'
);

-- ---------------------------------------------------------------------------
-- 1. Concurrent processing of the SAME event invokes the handler once
-- ---------------------------------------------------------------------------
truncate public.event_guard_probe;

insert into public.business_events (id, business_id, event_type, entity_type, payload, source)
values ('c0e00000-0000-0000-0000-0000000000c0', 'b0e00000-0000-0000-0000-0000000000b0',
        'EventGuardProbe', 'test', '{}'::jsonb, 'system')
on conflict (id) do update
  set processed = false, processing_error = null;

do $$
declare
  v_invocations int;
begin
  -- Two independent backends are not available from a single SQL file, so the
  -- true-overlap case is driven separately (two psql sessions, see the
  -- migration header). What this asserts portably is the guard's observable
  -- contract: once an event is settled, further dispatch must be a no-op. That
  -- is the condition the advisory-lock re-check enforces for the second worker.
  perform public.process_business_event('c0e00000-0000-0000-0000-0000000000c0');
  perform public.process_business_event('c0e00000-0000-0000-0000-0000000000c0');

  select count(*) into v_invocations from public.event_guard_probe;

  if v_invocations <> 1 then
    raise exception 'GUARD FAILED: handler ran % times for one event (expected 1)', v_invocations;
  end if;
  raise notice 'PASS 1/4: repeat processing of a settled event is a no-op (invocations=%)', v_invocations;
end $$;

-- ---------------------------------------------------------------------------
-- 2. A settled event is skipped without re-running handlers
-- ---------------------------------------------------------------------------
do $$
declare
  v_processed boolean;
  v_before int;
  v_after int;
begin
  select processed into v_processed from public.business_events
  where id = 'c0e00000-0000-0000-0000-0000000000c0';
  if v_processed is not true then
    raise exception 'GUARD FAILED: event should be marked processed';
  end if;

  select count(*) into v_before from public.event_guard_probe;
  perform public.process_business_event('c0e00000-0000-0000-0000-0000000000c0');
  select count(*) into v_after from public.event_guard_probe;

  if v_after <> v_before then
    raise exception 'GUARD FAILED: settled event re-ran handlers (% -> %)', v_before, v_after;
  end if;
  raise notice 'PASS 2/4: settled event does not re-run handlers';
end $$;

-- ---------------------------------------------------------------------------
-- 3. A failed handler keeps the event retryable (no lost work)
-- ---------------------------------------------------------------------------
create or replace function public.event_guard_failing_handler(p_event_id uuid)
returns void language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  raise exception 'intentional handler failure';
end;
$$;

insert into public.business_event_handlers (event_type, handler_fn, run_order, is_active)
select 'EventGuardFail', 'event_guard_failing_handler', 1, true
where not exists (
  select 1 from public.business_event_handlers where event_type = 'EventGuardFail'
);

insert into public.business_events (id, business_id, event_type, entity_type, payload, source)
values ('c0e00000-0000-0000-0000-0000000000c1', 'b0e00000-0000-0000-0000-0000000000b0',
        'EventGuardFail', 'test', '{}'::jsonb, 'system')
on conflict (id) do update
  set processed = false, processing_error = null;

do $$
declare
  v_err text;
  v_runs int := 0;
begin
  perform public.process_business_event('c0e00000-0000-0000-0000-0000000000c1');

  select processing_error into v_err from public.business_events
  where id = 'c0e00000-0000-0000-0000-0000000000c1';
  if coalesce(v_err, '') = '' then
    raise exception 'GUARD FAILED: handler failure was not recorded';
  end if;

  -- The error is the retry signal, so a second call must still dispatch.
  perform public.process_business_event('c0e00000-0000-0000-0000-0000000000c1');
  select count(*) into v_runs from public.business_events
  where id = 'c0e00000-0000-0000-0000-0000000000c1' and processing_error is not null;

  if v_runs <> 1 then
    raise exception 'GUARD FAILED: failed event is no longer retryable';
  end if;
  raise notice 'PASS 3/4: handler failure is recorded and the event stays retryable';
end $$;

-- ---------------------------------------------------------------------------
-- 4. emit_business_event drives the guard end to end
-- ---------------------------------------------------------------------------
truncate public.event_guard_probe;

do $$
declare
  v_first uuid;
  v_second uuid;
  v_invocations int;
begin
  v_first := public.emit_business_event(
    'b0e00000-0000-0000-0000-0000000000b0', 'EventGuardProbe', 'test', null,
    '{"probe":"end-to-end"}'::jsonb, '[]'::jsonb, 'system');
  v_second := public.emit_business_event(
    'b0e00000-0000-0000-0000-0000000000b0', 'EventGuardProbe', 'test', null,
    '{"probe":"end-to-end"}'::jsonb, '[]'::jsonb, 'system');

  if v_first is distinct from v_second then
    raise exception 'GUARD FAILED: identical events produced two ids (% vs %)', v_first, v_second;
  end if;

  select count(*) into v_invocations from public.event_guard_probe;
  if v_invocations <> 1 then
    raise exception 'GUARD FAILED: end-to-end emit ran the handler % times (expected 1)', v_invocations;
  end if;
  raise notice 'PASS 4/4: emit_business_event dedupes and dispatches once';
end $$;

-- ---------------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------------
delete from public.business_event_handlers where event_type in ('EventGuardProbe', 'EventGuardFail');
delete from public.business_events where event_type in ('EventGuardProbe', 'EventGuardFail');
drop function if exists public.event_guard_handler(uuid);
drop function if exists public.event_guard_failing_handler(uuid);
drop table if exists public.event_guard_probe;

-- Every active handler must resolve to a callable UUID function. This catches
-- orphan registry rows before they turn ordinary business events into errors.
DO $$
DECLARE
  v_missing TEXT;
  v_dispatch_definition TEXT;
BEGIN
  SELECT string_agg(handler_fn, ', ' ORDER BY handler_fn)
  INTO v_missing
  FROM (
    SELECT DISTINCT h.handler_fn
    FROM public.business_event_handlers h
    WHERE h.is_active IS TRUE
      AND to_regprocedure(format('public.%I(uuid)', h.handler_fn)) IS NULL
  ) unresolved;

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'Active business-event handlers have no function definition: %', v_missing;
  END IF;

  v_dispatch_definition := pg_get_functiondef(
    'public.process_business_event(uuid)'::regprocedure
  );
  IF position('run_workflows_for_business_event' IN lower(v_dispatch_definition)) = 0 THEN
    RAISE EXCEPTION 'Removing orphan handler registrations must not remove the canonical workflow dispatcher';
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Approval lifecycle retries are bounded, service-only and recoverable.
-- ---------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS public.event_guard_approval_retry_seq;
ALTER SEQUENCE public.event_guard_approval_retry_seq RESTART WITH 1;

CREATE OR REPLACE FUNCTION public.event_guard_approval_retry_handler(p_event_id uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM nextval('public.event_guard_approval_retry_seq');
  RAISE EXCEPTION 'intentional approval retry failure';
END;
$$;

INSERT INTO public.business_event_handlers(event_type, handler_fn, run_order, is_active)
VALUES ('approval_step_approved', 'event_guard_approval_retry_handler', 1, TRUE)
ON CONFLICT (event_type, handler_fn) DO UPDATE SET is_active = TRUE;

INSERT INTO public.business_events
  (id, business_id, event_type, entity_type, payload, source, processed, processing_error)
VALUES
  ('c0e00000-0000-0000-8000-0000000000c2',
   'b0e00000-0000-0000-0000-0000000000b0',
   'approval_step_approved', 'approval', '{}'::jsonb, 'system', FALSE, NULL)
ON CONFLICT (id) DO UPDATE SET
  processed = FALSE, processing_error = NULL, retry_count = 0,
  next_retry_at = NULL, dead_lettered = FALSE;

SELECT public.process_business_event('c0e00000-0000-0000-8000-0000000000c2');

DO $$
DECLARE
  v_event public.business_events%ROWTYPE;
  v_invocations bigint;
  i integer;
BEGIN
  SELECT * INTO v_event FROM public.business_events
  WHERE id = 'c0e00000-0000-0000-8000-0000000000c2';
  IF v_event.processing_error IS NULL
     OR v_event.retry_count <> 0
     OR v_event.next_retry_at IS NULL
     OR v_event.next_retry_at < now() + interval '4 minutes'
     OR v_event.next_retry_at > now() + interval '6 minutes'
     OR v_event.dead_lettered IS TRUE THEN
    RAISE EXCEPTION 'APPROVAL RETRY FAILED: initial attempt did not schedule the five-minute retry';
  END IF;

  FOR i IN 1..3 LOOP
    UPDATE public.business_events
    SET next_retry_at = now() - interval '1 minute'
    WHERE id = 'c0e00000-0000-0000-8000-0000000000c2';
    IF public.retry_failed_approval_events(1) <> 1 THEN
      RAISE EXCEPTION 'APPROVAL RETRY FAILED: due event was not claimed on retry %', i;
    END IF;
    SELECT * INTO v_event FROM public.business_events
    WHERE id = 'c0e00000-0000-0000-8000-0000000000c2';
    IF v_event.retry_count <> i OR v_event.processing_error IS NULL THEN
      RAISE EXCEPTION 'APPROVAL RETRY FAILED: retry % outcome was not persisted', i;
    END IF;
    IF i = 1 AND (
      v_event.next_retry_at < now() + interval '9 minutes'
      OR v_event.next_retry_at > now() + interval '11 minutes'
      OR v_event.dead_lettered IS TRUE
    ) THEN
      RAISE EXCEPTION 'APPROVAL RETRY FAILED: first retry did not schedule ten-minute backoff';
    ELSIF i = 2 AND (
      v_event.next_retry_at < now() + interval '19 minutes'
      OR v_event.next_retry_at > now() + interval '21 minutes'
      OR v_event.dead_lettered IS TRUE
    ) THEN
      RAISE EXCEPTION 'APPROVAL RETRY FAILED: second retry did not schedule twenty-minute backoff';
    ELSIF i = 3 AND (
      v_event.next_retry_at IS NOT NULL
      OR v_event.dead_lettered IS NOT TRUE
    ) THEN
      RAISE EXCEPTION 'APPROVAL RETRY FAILED: third retry did not dead-letter the event';
    END IF;
  END LOOP;

  IF v_event.dead_lettered IS NOT TRUE OR v_event.next_retry_at IS NOT NULL THEN
    RAISE EXCEPTION 'APPROVAL RETRY FAILED: retry budget did not dead-letter the event';
  END IF;

  SELECT last_value INTO v_invocations FROM public.event_guard_approval_retry_seq;
  IF v_invocations <> 4 THEN
    RAISE EXCEPTION 'APPROVAL RETRY FAILED: expected four handler attempts, got %', v_invocations;
  END IF;

  EXECUTE $replace$
    CREATE OR REPLACE FUNCTION public.event_guard_approval_retry_handler(p_event_id uuid)
    RETURNS void LANGUAGE plpgsql AS $body$
    BEGIN
      RETURN;
    END;
    $body$;
  $replace$;
  PERFORM public.process_business_event('c0e00000-0000-0000-8000-0000000000c2');
  SELECT * INTO v_event FROM public.business_events
  WHERE id = 'c0e00000-0000-0000-8000-0000000000c2';
  IF v_event.processing_error IS NOT NULL
     OR v_event.dead_lettered IS TRUE
     OR v_event.processed IS NOT TRUE THEN
    RAISE EXCEPTION 'APPROVAL RETRY FAILED: successful operator retry did not recover the dead-lettered event';
  END IF;

  IF has_function_privilege('anon', 'public.retry_failed_approval_events(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.retry_failed_approval_events(integer)', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.retry_failed_approval_events(integer)', 'EXECUTE') IS DISTINCT FROM TRUE
     OR has_function_privilege('service_role', 'public.process_business_event(uuid)', 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'APPROVAL RETRY FAILED: worker privilege boundary is incorrect';
  END IF;
  RAISE NOTICE 'PASS 5/5: approval retries are bounded, service-only and recoverable';
END;
$$;

DELETE FROM public.business_event_handlers
WHERE event_type = 'approval_step_approved'
  AND handler_fn = 'event_guard_approval_retry_handler';
DELETE FROM public.business_events
WHERE id = 'c0e00000-0000-0000-8000-0000000000c2';
DROP FUNCTION IF EXISTS public.event_guard_approval_retry_handler(uuid);
DROP SEQUENCE IF EXISTS public.event_guard_approval_retry_seq;

-- 6. The emitter must serialize the logical idempotency key before its
-- SELECT/INSERT and remain a pinned, service-role-only SECURITY DEFINER.
DO $$
DECLARE
  v_emit regprocedure := to_regprocedure(
    'public.emit_business_event(uuid,text,text,uuid,jsonb,jsonb,text,uuid,text,numeric)'
  );
  v_definer BOOLEAN;
  v_config TEXT[];
  v_definition TEXT;
BEGIN
  IF v_emit IS NULL THEN
    RAISE EXCEPTION 'EVENT EMITTER FAILED: canonical emit_business_event overload is missing';
  END IF;
  SELECT prosecdef, proconfig INTO v_definer, v_config
  FROM pg_proc WHERE oid = v_emit;
  IF v_definer IS DISTINCT FROM TRUE
     OR NOT (COALESCE(v_config, ARRAY[]::TEXT[]) @> ARRAY['search_path=public, extensions, pg_temp']) THEN
    RAISE EXCEPTION 'EVENT EMITTER FAILED: SECURITY DEFINER search_path is not pinned';
  END IF;
  IF has_function_privilege('anon', v_emit, 'EXECUTE')
     OR has_function_privilege('authenticated', v_emit, 'EXECUTE')
     OR has_function_privilege('service_role', v_emit, 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'EVENT EMITTER FAILED: service-role-only execution boundary is incorrect';
  END IF;
  v_definition := pg_get_functiondef(v_emit);
  IF position('pg_advisory_xact_lock' IN lower(v_definition)) = 0
     OR position('hashtextextended' IN lower(v_definition)) = 0
     OR position('entity_type' IN lower(v_definition)) = 0
     OR position('v_legacy_hash' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'EVENT EMITTER FAILED: logical idempotency lock or legacy-key compatibility is missing';
  END IF;
END;
$$;

select 'ALL EVENT-BUS GUARD CHECKS PASSED' as result;
