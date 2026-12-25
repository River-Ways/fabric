-- The calendar UI calls only the business-scoped 3-argument overload.
-- Its result columns must match the current events table contract.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_scoped oid := to_regprocedure('public.get_events_in_range(uuid,timestamp with time zone,timestamp with time zone)');
  v_legacy oid := to_regprocedure('public.get_events_in_range(timestamp with time zone,timestamp with time zone)');
  v_result text;
BEGIN
  IF v_scoped IS NULL THEN
    RAISE EXCEPTION 'business-scoped get_events_in_range(uuid,timestamptz,timestamptz) is missing';
  END IF;
  IF v_legacy IS NOT NULL THEN
    RAISE EXCEPTION 'obsolete unscoped get_events_in_range(timestamptz,timestamptz) overload was reintroduced';
  END IF;

  SELECT pg_get_function_result(v_scoped) INTO v_result;
  IF v_result NOT ILIKE '%start_time timestamp with time zone%'
     OR v_result NOT ILIKE '%end_time timestamp with time zone%' THEN
    RAISE EXCEPTION 'calendar RPC result no longer matches events.start_time/end_time contract: %', v_result;
  END IF;
END;
$$;
