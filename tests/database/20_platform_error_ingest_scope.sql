-- Regression contract for the deliberately re-exposed platform error ingest RPC.
-- It is browser-callable only after caller scoping and rate limiting are present;
-- platform error rows and rate-limit rows remain inaccessible directly.
DO $$
DECLARE
  fn regprocedure := to_regprocedure('public.log_platform_error(text,text,text,text,uuid,text,uuid)');
  body text;
BEGIN
  IF fn IS NULL THEN
    RAISE EXCEPTION 'FAIL: log_platform_error is missing';
  END IF;
  IF has_function_privilege('anon', fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute log_platform_error';
  END IF;
  IF NOT has_function_privilege('authenticated', fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated cannot report frontend errors';
  END IF;
  IF NOT has_function_privilege('service_role', fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot report trusted server errors';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.platform_error_events'::regclass) THEN
    RAISE EXCEPTION 'FAIL: platform_error_events RLS is disabled';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.platform_error_ingest_limits'::regclass) THEN
    RAISE EXCEPTION 'FAIL: platform_error_ingest_limits RLS is disabled';
  END IF;
  IF has_table_privilege('authenticated', 'public.platform_error_events', 'SELECT')
     OR has_table_privilege('authenticated', 'public.platform_error_events', 'INSERT')
     OR has_table_privilege('authenticated', 'public.platform_error_events', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.platform_error_events', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated has direct platform_error_events table access';
  END IF;
  IF has_table_privilege('authenticated', 'public.platform_error_ingest_limits', 'SELECT')
     OR has_table_privilege('authenticated', 'public.platform_error_ingest_limits', 'INSERT')
     OR has_table_privilege('authenticated', 'public.platform_error_ingest_limits', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.platform_error_ingest_limits', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated has direct ingest-limit table access';
  END IF;

  body := pg_get_functiondef(fn);
  IF position('auth.uid()' IN body) = 0
     OR position('platform_error_ingest_limits' IN body) = 0
     OR position('v_count > 30' IN body) = 0
     OR position('p_source <> ''frontend''' IN body) = 0
     OR position('= ''critical''' IN body) = 0 THEN
    RAISE EXCEPTION 'FAIL: log_platform_error is missing caller identity, source/severity restrictions, or rate-limit enforcement';
  END IF;
  RAISE NOTICE 'PASS: platform error ingest is scoped, rate-limited, and table access remains denied';
END;
$$;
