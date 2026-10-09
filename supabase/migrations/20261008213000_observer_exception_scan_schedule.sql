-- 20261008213000_observer_exception_scan_schedule.sql
--
-- The Observer page could never show a single exception.
--
-- `ObserverView.tsx` reads `attention_exceptions`. The table is written only by
-- `scan_exceptions(p_business_id)`, which `zz_rpc_role_authorization_closure`
-- deliberately restricts to `service_role` because it is a cross-cutting
-- scanner. Nothing then scheduled it: no pg_cron job, no edge function, no
-- frontend caller. So the page rendered its empty state for every business
-- permanently — the same silent dead-end class as the org chart before
-- `set_reporting_manager` had a caller.
--
-- The service_role restriction is correct and stays. What was missing is the
-- fan-out the other scanners already have (`scan_all_business_data_quality`,
-- `detect_customer_inactive_all`) scheduled on pg_cron. Add it here, mirroring
-- that established shape: best-effort per business, guarded so a database
-- without pg_cron no-ops.

CREATE OR REPLACE FUNCTION public.scan_all_business_exceptions()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $fn$
DECLARE
  v_n INTEGER := 0;
  b UUID;
BEGIN
  -- Every business that has a staff record is an operating business worth
  -- scanning. Best-effort per business: one failure must not abort the sweep.
  FOR b IN SELECT DISTINCT business_id FROM public.staff WHERE business_id IS NOT NULL LOOP
    BEGIN
      PERFORM public.scan_exceptions(b);
      v_n := v_n + 1;
    EXCEPTION WHEN OTHERS THEN NULL; END;
  END LOOP;
  RETURN v_n;
END;
$fn$;

REVOKE ALL ON FUNCTION public.scan_all_business_exceptions() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.scan_all_business_exceptions() TO service_role;

COMMENT ON FUNCTION public.scan_all_business_exceptions() IS
  'Scheduled fan-out for scan_exceptions. ObserverView reads attention_exceptions, which nothing populated before this job existed.';

-- Schedule it hourly. Guarded so a bare postgres without pg_cron no-ops
-- (matches 051/092). Unschedule first so a re-apply updates rather than dupes.
DO $$
BEGIN
  PERFORM extensions.cron.unschedule('avenize-observer-exception-scan');
EXCEPTION WHEN OTHERS THEN NULL;
END$$;

DO $$
BEGIN
  PERFORM extensions.cron.schedule(
    'avenize-observer-exception-scan',
    '20 * * * *',                       -- minute 20 of every hour
    $job$ SELECT public.scan_all_business_exceptions(); $job$
  );
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'pg_cron avenize-observer-exception-scan not scheduled: %', SQLERRM;
END$$;
