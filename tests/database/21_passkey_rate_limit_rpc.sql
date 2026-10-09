DO $$
DECLARE
  fn REGPROCEDURE := to_regprocedure('public.consume_auth_rate_limit(text,text,integer,integer,integer)');
  v_identifier TEXT := 'ci-passkey-rate-test-' || gen_random_uuid()::TEXT;
  r RECORD;
BEGIN
  IF fn IS NULL THEN RAISE EXCEPTION 'FAIL: consume_auth_rate_limit RPC missing'; END IF;
  IF has_function_privilege('anon', fn, 'EXECUTE')
     OR has_function_privilege('authenticated', fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: browser role can call consume_auth_rate_limit directly';
  END IF;
  IF NOT has_function_privilege('service_role', fn, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot call consume_auth_rate_limit';
  END IF;

  SELECT * INTO r FROM public.consume_auth_rate_limit(v_identifier, 'passkey_login', 3, 60, 60);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 1 THEN RAISE EXCEPTION 'FAIL: first attempt'; END IF;
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_identifier, 'passkey_login', 3, 60, 60);
  IF r.allowed IS DISTINCT FROM TRUE OR r.attempts <> 2 THEN RAISE EXCEPTION 'FAIL: second attempt'; END IF;
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_identifier, 'passkey_login', 3, 60, 60);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 3 OR r.retry_after <= 0 THEN
    RAISE EXCEPTION 'FAIL: threshold did not lock out third request';
  END IF;
  SELECT * INTO r FROM public.consume_auth_rate_limit(v_identifier, 'passkey_login', 3, 60, 60);
  IF r.allowed IS DISTINCT FROM FALSE OR r.attempts <> 3 THEN RAISE EXCEPTION 'FAIL: active lockout was not preserved'; END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier = v_identifier AND action = 'passkey_login';
  RAISE NOTICE 'PASS: atomic request limiter locks at threshold and is service-role-only';
END;
$$;
