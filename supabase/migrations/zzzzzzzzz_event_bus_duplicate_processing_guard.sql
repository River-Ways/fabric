-- Event-bus duplicate-processing guard.
--
-- process_business_event() is fired from inside emit_business_event() on every
-- business event. It had no claim: it read the event, unconditionally reset
-- processed = FALSE, ran every registered handler, then set processed = TRUE.
-- Two overlapping calls therefore BOTH run every handler, so each side effect
-- is applied twice — duplicate ledger/cashflow rows, duplicate notifications,
-- duplicate emails, duplicate relationship edges.
--
-- Two distinct guards are required:
-- 1. emit_business_event serializes the full logical idempotency key before
--    SELECT/INSERT, so concurrent emitters return the same event row.
-- 2. process_business_event serializes by event id and re-checks processed,
--    so concurrent workers cannot run handlers twice for that row.
-- Both locks are transaction-scoped and released automatically at commit or
-- rollback. Advisory locks are per-database, matching event ownership. The
-- true-overlap shell test exercises both races with a sleeping handler.
--
-- The handler loop continues after individual failures and records a
-- complete per-attempt error. Only approval lifecycle events receive a bounded,
-- idempotent automatic retry schedule; other event types remain manual until
-- their handler side effects are independently certified.

ALTER TABLE public.business_events
  ADD COLUMN IF NOT EXISTS retry_count INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS next_retry_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS dead_lettered BOOLEAN NOT NULL DEFAULT FALSE;

COMMENT ON COLUMN public.business_events.retry_count IS
  'Number of retry attempts after initial delivery for approval lifecycle events, whether manual or automatic.';
COMMENT ON COLUMN public.business_events.next_retry_at IS
  'Next bounded automatic retry time for approval events with a recorded processing error.';
COMMENT ON COLUMN public.business_events.dead_lettered IS
  'True after the bounded approval-event retry budget is exhausted; requires operator review.';

CREATE INDEX IF NOT EXISTS idx_business_events_approval_retry_due
  ON public.business_events (next_retry_at, id)
  WHERE event_type IN ('approval_step_approved', 'approval_approved', 'approval_rejected')
    AND processing_error IS NOT NULL
    AND dead_lettered IS FALSE;

create or replace function public.process_business_event(p_event_id uuid)
returns void language plpgsql security definer
set search_path=public,extensions,pg_temp
as $$
declare
  ev record;
  h record;
  v_err text;
  v_all_errors text := NULL;
  v_handler_errors text := NULL;
  v_final_error text;
  v_is_retry boolean := false;
  v_auto_retryable boolean := false;
  v_retry_count integer := 0;
  v_next_retry_at timestamptz;
  v_dead_lettered boolean := false;
begin
  -- Serialize dispatches for the same event. Re-check after acquiring the
  -- lock so a concurrent worker cannot repeat completed side effects.
  perform pg_advisory_xact_lock(hashtext('business_event'), hashtext(p_event_id::text));

  select * into ev from public.business_events where id = p_event_id;
  if not found then return; end if;

  v_is_retry := coalesce(ev.processing_error, '') <> '';
  v_auto_retryable := ev.event_type IN (
    'approval_step_approved', 'approval_approved', 'approval_rejected'
  );
  v_retry_count := coalesce(ev.retry_count, 0);

  -- A clean processed event is settled. A recorded failure is retryable.
  if ev.processed is true and coalesce(ev.processing_error, '') = '' then
    return;
  end if;

  -- Clear the previous attempt's error; the final update below writes the
  -- complete result for this attempt after all handlers and workflows run.
  update public.business_events
  set processed = false, processing_error = NULL
  where id = p_event_id;

  for h in
    select handler_fn from public.business_event_handlers
    where event_type = ev.event_type and is_active
    order by run_order
  loop
    begin
      execute format('select %I(%L)', h.handler_fn, p_event_id);
    exception when others then
      v_err := h.handler_fn || ': ' || sqlerrm;
      v_all_errors := concat_ws(E'\n', v_all_errors, v_err);
    end;
  end loop;

  begin
    perform public.run_workflows_for_business_event(p_event_id);
  exception when others then
    v_err := 'workflow_bridge: ' || sqlerrm;
    v_all_errors := concat_ws(E'\n', v_all_errors, v_err);
  end;

  -- Some best-effort handlers record their own errors on the event rather
  -- than raising. Preserve those alongside failures caught above.
  select NULLIF(processing_error, '') into v_handler_errors
  from public.business_events where id = p_event_id;

  v_final_error := NULLIF(concat_ws(E'\n', v_handler_errors, v_all_errors), '');

  -- Only the approval lifecycle has an audited, idempotent automatic retry
  -- path. Other event types remain manually retryable through the service RPC.
  IF v_final_error IS NOT NULL AND v_auto_retryable THEN
    IF v_is_retry THEN
      v_retry_count := v_retry_count + 1;
    END IF;
    v_dead_lettered := v_retry_count >= 3;
    v_next_retry_at := CASE
      WHEN v_dead_lettered THEN NULL
      ELSE now() + make_interval(mins => CASE v_retry_count
        WHEN 0 THEN 5
        WHEN 1 THEN 10
        WHEN 2 THEN 20
        ELSE 40
      END)
    END;
  ELSE
    v_next_retry_at := NULL;
    v_dead_lettered := false;
  END IF;

  update public.business_events
  set processed = true,
      processed_at = now(),
      processing_error = v_final_error,
      retry_count = v_retry_count,
      next_retry_at = v_next_retry_at,
      dead_lettered = v_dead_lettered
  where id = p_event_id;
end;
$$;

revoke all on function public.process_business_event(uuid) from public, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.process_business_event(uuid) TO service_role;

comment on function public.process_business_event(uuid) is
  'Dispatch a business event under a per-event advisory lock. Persists each attempt outcome, schedules bounded retries only for idempotent approval lifecycle events, and dead-letters after three retries.';


-- Serialize the logical event key before the idempotency lookup. The
-- per-row lock in process_business_event cannot prevent two concurrent
-- emitters from inserting two different rows for the same logical event.
CREATE OR REPLACE FUNCTION public.emit_business_event(
  p_business_id UUID,
  p_event_type TEXT,
  p_entity_type TEXT,
  p_entity_id UUID DEFAULT NULL,
  p_payload JSONB DEFAULT '{}'::JSONB,
  p_related_entities JSONB DEFAULT '[]'::JSONB,
  p_source TEXT DEFAULT 'system',
  p_actor_id UUID DEFAULT NULL,
  p_capture_mode TEXT DEFAULT NULL,
  p_confidence NUMERIC DEFAULT NULL
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_id UUID;
  v_hash TEXT;
  v_legacy_hash TEXT;
  v_payload JSONB := COALESCE(p_payload, '{}'::JSONB);
BEGIN
  IF p_business_id IS NULL OR p_event_type IS NULL OR p_entity_type IS NULL THEN
    RAISE EXCEPTION 'business_id, event_type and entity_type are required'
      USING ERRCODE = '22023';
  END IF;

  v_hash := md5(
    p_business_id::TEXT || '|' || p_event_type || '|' || p_entity_type || '|' ||
    COALESCE(p_entity_id::TEXT, '') || '|' || v_payload::TEXT
  );
  -- Match rows created by the legacy key as well, avoiding duplicates for
  -- previously emitted events after this forward-only migration.
  v_legacy_hash := md5(
    p_business_id::TEXT || '|' || p_event_type || '|' ||
    COALESCE(p_entity_id::TEXT, '') || '|' || v_payload::TEXT
  );

  PERFORM pg_advisory_xact_lock(
    hashtextextended('business_event_emit|' || v_hash, 0)
  );

  SELECT be.id INTO v_id
  FROM public.business_events be
  WHERE be.business_id = p_business_id
    AND be.event_type = p_event_type
    AND be.entity_type = p_entity_type
    AND be.entity_id IS NOT DISTINCT FROM p_entity_id
    AND (
      md5(
        be.business_id::TEXT || '|' || be.event_type || '|' || be.entity_type || '|' ||
        COALESCE(be.entity_id::TEXT, '') || '|' || COALESCE(be.payload, '{}'::JSONB)::TEXT
      ) = v_hash
      OR
      md5(
        be.business_id::TEXT || '|' || be.event_type || '|' ||
        COALESCE(be.entity_id::TEXT, '') || '|' || COALESCE(be.payload, '{}'::JSONB)::TEXT
      ) = v_legacy_hash
    )
  ORDER BY be.occurred_at DESC
  LIMIT 1;

  IF v_id IS NOT NULL THEN
    RETURN v_id;
  END IF;

  INSERT INTO public.business_events (
    business_id, event_type, entity_type, entity_id, payload,
    related_entities, source, actor_id, capture_mode, confidence
  ) VALUES (
    p_business_id, p_event_type, p_entity_type, p_entity_id, v_payload,
    COALESCE(p_related_entities, '[]'::JSONB), COALESCE(p_source, 'system'),
    p_actor_id, p_capture_mode, p_confidence
  ) RETURNING id INTO v_id;

  PERFORM public.process_business_event(v_id);
  RETURN v_id;
END;
$$;

COMMENT ON FUNCTION public.emit_business_event(UUID, TEXT, TEXT, UUID, JSONB, JSONB, TEXT, UUID, TEXT, NUMERIC) IS
  'Idempotently emits and dispatches a business event. A transaction-scoped advisory lock serializes the full logical key before lookup/insert; the key includes business, event, entity type, entity id and payload, with legacy-key matching for forward compatibility.';
  
CREATE OR REPLACE FUNCTION public.retry_failed_approval_events(p_limit INTEGER DEFAULT 50)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_event RECORD;
  v_limit INTEGER := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_attempted INTEGER := 0;
  v_claimed BOOLEAN;
BEGIN
  -- Never take the event row lock before the dispatcher's advisory lock.
  -- The old FOR UPDATE SKIP LOCKED loop inverted this order and could
  -- deadlock: the retry worker held the row while waiting for the dispatcher,
  -- and the dispatcher held the advisory lock while waiting to update the row.
  --
  -- Read candidate IDs without locking, serialize each candidate using the
  -- exact same per-event advisory lock as process_business_event(), then
  -- revalidate and lock the row. A second worker that waited behind the first
  -- will see the committed outcome and skip the event if it is no longer due.
  FOR v_event IN
    SELECT id
    FROM public.business_events
    WHERE event_type IN ('approval_step_approved', 'approval_approved', 'approval_rejected')
      AND processed IS TRUE
      AND COALESCE(processing_error, '') <> ''
      AND next_retry_at IS NOT NULL
      AND next_retry_at <= now()
      AND dead_lettered IS FALSE
    ORDER BY next_retry_at, id
    LIMIT v_limit
  LOOP
    PERFORM pg_advisory_xact_lock(
      hashtext('business_event'),
      hashtext(v_event.id::text)
    );

    v_claimed := FALSE;
    PERFORM 1
    FROM public.business_events
    WHERE id = v_event.id
      AND event_type IN ('approval_step_approved', 'approval_approved', 'approval_rejected')
      AND processed IS TRUE
      AND COALESCE(processing_error, '') <> ''
      AND next_retry_at IS NOT NULL
      AND next_retry_at <= now()
      AND dead_lettered IS FALSE
    FOR UPDATE;

    v_claimed := FOUND;
    IF v_claimed THEN
      PERFORM public.process_business_event(v_event.id);
      v_attempted := v_attempted + 1;
    END IF;
  END LOOP;
  RETURN v_attempted;
END;
$$;

REVOKE ALL ON FUNCTION public.retry_failed_approval_events(INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.retry_failed_approval_events(INTEGER)
  TO service_role;
COMMENT ON FUNCTION public.retry_failed_approval_events(INTEGER) IS
  'Service-role worker for bounded, idempotent retries of approval lifecycle events only; other event types are excluded until their handler side effects are certified.';

-- A later lifecycle migration registers handler_global_business_event for
-- seventeen event types, but no migration defines that function. Remove only
-- those orphan rows: run_workflows_for_business_event remains the canonical
-- workflow dispatcher and continues to run for every event.
DO $$
DECLARE
  v_removed INTEGER;
BEGIN
  IF to_regprocedure('public.handler_global_business_event(uuid)') IS NULL THEN
    DELETE FROM public.business_event_handlers
    WHERE handler_fn = 'handler_global_business_event';
    GET DIAGNOSTICS v_removed = ROW_COUNT;
    RAISE NOTICE 'Removed % orphaned handler_global_business_event registrations', v_removed;
  END IF;
END
$$;
