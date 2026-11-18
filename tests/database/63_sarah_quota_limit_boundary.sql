-- Regression: authenticated callers cannot raise Sarah's daily quota by
-- supplying a larger p_limit. Trusted service_role may pass a server-derived
-- limit (1..1000); browser callers are fixed to the default 100.
DO $ads_gate_sarah_quota_privileges$
DECLARE
  v_oid oid := to_regprocedure('public.consume_sarah_daily_quota(uuid,integer)');
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Sarah quota RPC is missing';
  END IF;
  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute Sarah quota RPC';
  END IF;
  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Sarah quota RPC grants are incorrect';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.sarah_daily_usage'::regclass) THEN
    RAISE EXCEPTION 'Sarah daily usage table must have RLS enabled';
  END IF;
  IF has_table_privilege('anon', 'public.sarah_daily_usage', 'SELECT')
     OR has_table_privilege('authenticated', 'public.sarah_daily_usage', 'SELECT')
     OR has_table_privilege('authenticated', 'public.sarah_daily_usage', 'INSERT')
     OR has_table_privilege('authenticated', 'public.sarah_daily_usage', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.sarah_daily_usage', 'DELETE') THEN
    RAISE EXCEPTION 'Sarah daily usage table is directly accessible to browser roles';
  END IF;
END
$ads_gate_sarah_quota_privileges$;

-- ci_shim honors the role claim and defaults to authenticated. A
-- browser-selected limit above 100 must fail before business-id validation.
DO $ads_gate_sarah_quota_limit$
BEGIN
  PERFORM set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  BEGIN
    PERFORM public.consume_sarah_daily_quota(NULL, 101);
    RAISE EXCEPTION 'authenticated caller raised Sarah quota above 100';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      NULL;
  END;

  -- The documented/default limit is accepted; NULL business id then reaches
  -- normal request validation rather than the server-controlled limit guard.
  BEGIN
    PERFORM public.consume_sarah_daily_quota(NULL, 100);
    RAISE EXCEPTION 'expected NULL business id to be rejected';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      NULL;
  END;

  -- Trusted service_role may supply a server-derived tier limit. A NULL
  -- business id must reach request validation, proving the role/limit guard
  -- passed without requiring a real tenant fixture.
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  BEGIN
    PERFORM public.consume_sarah_daily_quota(NULL, 500);
    RAISE EXCEPTION 'expected NULL business id to be rejected for service_role';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      NULL;
  END;
END
$ads_gate_sarah_quota_limit$;
