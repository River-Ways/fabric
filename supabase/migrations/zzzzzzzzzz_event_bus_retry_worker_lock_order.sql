-- Retry-worker lock ordering.
--
-- process_business_event() always acquires the per-event advisory lock before
-- it updates/locks the business_events row. The prior retry worker selected
-- rows FOR UPDATE and only then called process_business_event(), reversing that
-- order. A concurrent direct dispatcher could hold the advisory lock while
-- waiting for the row, as the worker held the row while waiting for the
-- advisory lock: a classic deadlock cycle.
--
-- Keep candidate discovery lock-free. For each candidate, acquire the same
-- advisory lock FIRST, then lock and re-check the row. The processor's
-- transaction-scoped acquisition is re-entrant in this transaction, so all
-- paths now use advisory-lock -> row-lock ordering. Re-checking after the lock
-- ensures a competing worker cannot process a recovered/rescheduled event.

CREATE OR REPLACE FUNCTION public.retry_failed_approval_events(p_limit INTEGER DEFAULT 50)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_candidate RECORD;
  v_event RECORD;
  v_limit INTEGER := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_attempted INTEGER := 0;
BEGIN
  FOR v_candidate IN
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
    -- Match process_business_event()'s lock order: advisory lock before row.
    PERFORM pg_advisory_xact_lock(
      hashtext('business_event'),
      hashtext(v_candidate.id::text)
    );

    SELECT *
    INTO v_event
    FROM public.business_events
    WHERE id = v_candidate.id
    FOR UPDATE;

    -- The candidate may have been recovered, rescheduled or dead-lettered
    -- while this worker waited for the per-event lock.
    IF FOUND
       AND v_event.event_type IN ('approval_step_approved', 'approval_approved', 'approval_rejected')
       AND v_event.processed IS TRUE
       AND COALESCE(v_event.processing_error, '') <> ''
       AND v_event.next_retry_at IS NOT NULL
       AND v_event.next_retry_at <= now()
       AND v_event.dead_lettered IS FALSE
    THEN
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
  'Service-role worker for bounded approval-event retries. Acquires the per-event advisory lock before the row lock, revalidates due state, and avoids lock-order inversion with concurrent direct dispatch.';
