-- Regression: clients cannot poison other users' lockout records through
-- SECURITY DEFINER RPCs, and the historical check operation is truly read-only.
DO $$
DECLARE
  v_id TEXT := 'security-lockout-regression-' || gen_random_uuid()::TEXT;
  v_locked_until TIMESTAMPTZ;
  v_result RECORD;
BEGIN
  IF has_function_privilege('anon', 'public.check_auth_rate_limit(text,text,integer,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.check_auth_rate_limit(text,text,integer,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: client role can execute check_auth_rate_limit';
  END IF;
  IF has_function_privilege('anon', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: client role can execute record_auth_failure';
  END IF;
  IF has_function_privilege('anon', 'public.reset_auth_rate_limit(text,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.reset_auth_rate_limit(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: client role can execute reset_auth_rate_limit';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.check_auth_rate_limit(text,text,integer,integer,integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.record_auth_failure(text,text,integer,integer,integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.reset_auth_rate_limit(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role lost the trusted auth rate-limit RPC grants';
  END IF;

  INSERT INTO public.auth_rate_limits(identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (v_id, 'login', 5, NOW(), NULL);

  SELECT * INTO v_result
  FROM public.check_auth_rate_limit(v_id, 'login', 1, 300, 86400);

  IF v_result.allowed IS DISTINCT FROM FALSE THEN
    RAISE EXCEPTION 'FAIL: check should report a threshold already reached';
  END IF;

  SELECT locked_until INTO v_locked_until
  FROM public.auth_rate_limits
  WHERE identifier = v_id AND action = 'login';

  IF v_locked_until IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: check_auth_rate_limit wrote/extended locked_until';
  END IF;

  DELETE FROM public.auth_rate_limits WHERE identifier = v_id AND action = 'login';
  RAISE NOTICE 'PASS: client lockout RPCs revoked; service role preserved; check is read-only';
END;
$$;
