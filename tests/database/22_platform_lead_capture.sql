DO $$
DECLARE
  limiter REGPROCEDURE := to_regprocedure('public.consume_platform_lead_rate_limit(text)');
  reader REGPROCEDURE := to_regprocedure('public.list_platform_leads(integer)');
  v_seed TEXT := 'ci-platform-lead-' || gen_random_uuid()::TEXT;
  v_key TEXT := md5(v_seed) || md5('platform-lead:' || v_seed);
  r RECORD;
  i INTEGER;
BEGIN
  IF limiter IS NULL THEN RAISE EXCEPTION 'FAIL: platform lead rate limiter missing'; END IF;
  IF reader IS NULL THEN RAISE EXCEPTION 'FAIL: platform lead admin reader missing'; END IF;

  IF has_function_privilege('anon', limiter, 'EXECUTE')
     OR has_function_privilege('authenticated', limiter, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: browser role can call platform lead limiter directly';
  END IF;
  IF NOT has_function_privilege('service_role', limiter, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot call platform lead limiter';
  END IF;

  IF has_function_privilege('anon', reader, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anonymous role can list platform leads';
  END IF;
  IF NOT has_function_privilege('authenticated', reader, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated role cannot reach admin-guarded platform lead RPC';
  END IF;

  SELECT * INTO r FROM public.consume_platform_lead_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN
    RAISE EXCEPTION 'FAIL: first platform lead request should pass';
  END IF;

  FOR i IN 2..5 LOOP
    SELECT * INTO r FROM public.consume_platform_lead_rate_limit(v_key);
    IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> i THEN
      RAISE EXCEPTION 'FAIL: request % should pass below threshold', i;
    END IF;
  END LOOP;

  SELECT * INTO r FROM public.consume_platform_lead_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 6 OR r.retry_after <= 0 THEN
    RAISE EXCEPTION 'FAIL: sixth platform lead request did not lock out';
  END IF;

  SELECT * INTO r FROM public.consume_platform_lead_rate_limit(v_key);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 6 THEN
    RAISE EXCEPTION 'FAIL: active platform lead lockout was not preserved';
  END IF;

  DELETE FROM public.platform_lead_rate_limits WHERE key_hash = v_key;
  RAISE NOTICE 'PASS: platform lead limiter fails closed at threshold; browser access is denied';
END;
$$;

BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', '', true);
DO $$
BEGIN
  PERFORM * FROM public.list_platform_leads(1);
  RAISE EXCEPTION 'FAIL: unauthenticated caller reached platform leads';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: platform lead reader denies callers without Riverways admin identity';
END;
$$;
ROLLBACK;
